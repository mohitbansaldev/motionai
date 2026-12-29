import 'dart:math' as math;

import '../../audio/auto_mix.dart';
import '../model/layer.dart';
import '../model/project.dart';

/// win-51: one row of the timeline.
class TimelineTrack {
  /// "V2", "A1"…
  final String label;

  /// video | voice | music | sfx | ambience | layer (one layer per row)
  final String kind;

  /// Number inside its kind, 0 = bottom video track / first audio track.
  final int lane;

  final List<Layer> layers;
  const TimelineTrack(this.label, this.kind, this.lane, this.layers);

  bool get isAudio => kind != 'video' && kind != 'layer';
}

/// win-51: Premiere-style tracks. Clips that do not play at the same time
/// share a track, so a scene with 300 layers fits in a dozen rows.
///
/// The picture never depends on it: the layer list stays the paint order,
/// and a clip is always on a higher track than every clip it covers.
/// [Layer.track] is the lowest track the user wants a clip on.
class TrackLayout {
  TrackLayout._();

  static const audioKinds = ['voice', 'music', 'sfx', 'ambience'];
  static const _eps = 1e-3;

  static bool overlaps(Layer a, Layer b) => a.start < b.end - _eps && b.start < a.end - _eps;

  /// Track number of every picture layer (0 = bottom), by layer id.
  static Map<String, int> videoLanes(List<Layer> layers) {
    final out = <String, int>{};
    final done = <Layer>[];
    for (final l in layers.reversed) {
      if (l.type == LayerType.audio) continue;
      var lane = math.max(0, l.track);
      for (final b in done) {
        final n = out[b.id]! + 1;
        if (n > lane && overlaps(l, b)) lane = n;
      }
      out[l.id] = lane;
      done.add(l);
    }
    return out;
  }

  /// Rows top to bottom: highest video track … V1, then voice, music, SFX.
  static List<TimelineTrack> tracks(Project p, List<Layer> layers) {
    final lanes = videoLanes(layers);
    final video = <int, List<Layer>>{};
    for (final l in layers) {
      final n = lanes[l.id];
      if (n != null) video.putIfAbsent(n, () => []).add(l);
    }
    final out = <TimelineTrack>[
      for (final n in video.keys.toList()..sort((a, b) => b - a)) TimelineTrack('V${n + 1}', 'video', n, video[n]!),
    ];
    var a = 0;
    for (final kind in audioKinds) {
      final list = [
        for (final l in layers)
          if (l.type == LayerType.audio && _audioKind(p, l) == kind) l,
      ]..sort((x, y) => x.start != y.start ? x.start.compareTo(y.start) : y.duration.compareTo(x.duration));
      final rows = <List<Layer>>[];
      for (final l in list) {
        var n = l.track.clamp(0, 30).toInt();
        while (n < rows.length && rows[n].any((o) => overlaps(o, l))) {
          n++;
        }
        while (rows.length <= n) {
          rows.add([]);
        }
        rows[n].add(l);
      }
      for (int n = 0; n < rows.length; n++) {
        if (rows[n].isNotEmpty) out.add(TimelineTrack('A${++a}', kind, n, rows[n]));
      }
    }
    return out;
  }

  static String _audioKind(Project p, Layer l) {
    final r = AutoMix.roleOf(p, l);
    return audioKinds.contains(r) ? r : 'music';
  }

  /// Place in the layer list that puts [l] over every clip it overlaps on a
  /// track below [lane] and under those on [lane] or higher.
  static int indexForLane(List<Layer> layers, Layer l, int lane) {
    final rest = [for (final o in layers) if (o.id != l.id) o];
    final lanes = videoLanes(rest);
    int? firstBelow, lastAbove;
    for (int i = 0; i < rest.length; i++) {
      final n = lanes[rest[i].id];
      if (n == null || !overlaps(rest[i], l)) continue;
      if (n < lane) {
        firstBelow ??= i;
      } else {
        lastAbove = i;
      }
    }
    if (firstBelow != null) return firstBelow;
    if (lastAbove != null) return lastAbove + 1;
    return math.min(layers.indexOf(l), rest.length);
  }
}
