import '../core/model/marker.dart';
import 'editor_controller.dart';

/// win-58: moving between the markers of the open comp.
extension MarkerNav on EditorController {
  /// Comp markers (no layer markers), in time order.
  List<Marker> get compMarkers =>
      [for (final m in comp.markers) if (m.layerId == null) m]..sort((a, b) => a.time.compareTo(b.time));

  /// The marker whose part is at [t]: the last one at or before it.
  Marker? markerAt(double t) {
    Marker? at;
    for (final m in compMarkers) {
      if (m.time <= t + comp.frameDuration / 2) at = m;
    }
    return at;
  }

  /// To the next ([dir] > 0) or previous marker. False when there is none.
  bool jumpMarker(int dir) {
    final half = comp.frameDuration / 2;
    final ms = compMarkers;
    Marker? to;
    if (dir > 0) {
      for (final m in ms.reversed) {
        if (m.time > time + half) to = m;
      }
    } else {
      // While playing, a press just after a marker still goes to the one before.
      final from = time - (playing ? 1.0 : half);
      for (final m in ms) {
        if (m.time < from) to = m;
      }
    }
    if (to == null) return false;
    seek(to.time);
    return true;
  }
}
