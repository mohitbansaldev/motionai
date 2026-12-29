// win-54: the pictures of the next seconds are loaded before the playhead gets
// there. Without this a shot was black (only its texts showed) for a moment
// the first time it was played.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/engine/precomp.dart';
import '../../core/model/layer.dart';
import '../../core/model/project.dart';
import 'layer_view.dart';

/// Files (path → decode width) of the pictures [comp] shows from [from] to
/// [to], pictures in nested comps included.
Map<String, int> picturesNear(Project p, Composition comp, double from, double to, {required int maxWidth}) {
  final want = <String, int>{};
  void walk(Composition c, double a, double b, int depth) {
    if (depth > kMaxPrecompDepth) return;
    for (final l in c.layers) {
      if (l.end < a || l.start > b) continue;
      if (l.type == LayerType.comp && l.visible) {
        final child = Precomp.childOf(p, l);
        if (child == null) continue;
        double at(double t) => l.sourceIn + (t - l.start) * l.speed;
        final x = at(math.max(a, l.start)), y = at(math.min(b, l.end));
        l.loop ? walk(child, 0, child.duration, depth + 1) : walk(child, math.min(x, y), math.max(x, y), depth + 1);
      } else if (l.type == LayerType.image) {
        if (!l.visible && !c.layers.any((o) => o.matte?.layerId == l.id)) continue;
        final m = p.media[l.mediaId];
        if (m != null) want['${m.path}|${math.min(l.width.round(), maxWidth)}'] = math.min(l.width.round(), maxWidth);
      }
    }
  }

  walk(comp, from, to, 0);
  return want;
}

/// Loads ahead of the playhead of the editor preview.
class PreviewPreload {
  static const ahead = 5.0, behind = 0.5;
  final Set<String> _asked = {};
  double _at = double.negativeInfinity;
  Object? _comp;
  int _run = 0;

  /// Call with every new time; works only when the playhead has moved on.
  void update(BuildContext context, Project p, Composition comp, double t) {
    if (identical(comp, _comp) && t >= _at && t < _at + 1) return;
    _at = t;
    _comp = comp;
    unawaited(_load(context, picturesNear(p, comp, t - behind, t + ahead, maxWidth: LayerView.draftImageSize), ++_run));
  }

  Future<void> _load(BuildContext context, Map<String, int> want, int run) async {
    _asked.removeWhere((k) => !want.containsKey(k));
    for (final e in want.entries) {
      if (run != _run || !context.mounted) return; // the playhead jumped
      if (!_asked.add(e.key)) continue;
      final path = e.key.substring(0, e.key.lastIndexOf('|'));
      await precacheImage(ResizeImage(FileImage(File(path)), width: math.max(1, e.value)), context, onError: (_, _) {});
    }
  }
}
