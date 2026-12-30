import 'dart:convert';
import 'dart:math' as math;

import '../model/layer.dart';
import '../model/project.dart';
import 'precomp.dart';

/// win-56: names a piece of a video by what is SEEN in it. Two exports that
/// would draw the same frames get the same key, so a finished piece is used
/// again after a stop, a restart or an edit somewhere else in the project.
///
/// Before, the key was made from the whole project file: opening the app again,
/// moving a sound or renaming a layer changed it, and the export began at 0 %.
class PartKey {
  PartKey._();

  /// Layer / comp fields that never change a pixel.
  static const _unseen = {'name', 'locked', 'track', 'markers', 'viewLayout', 'views', 'customViews', 'layers', 'volume'};

  /// Everything that decides how [p] looks from [t0] to [t1] (seconds on main).
  /// [settings]: size, frame rate, encoder… [stamp]: size + date of a file.
  static String text(Project p, double t0, double t1, String settings, {String Function(String path)? stamp}) {
    final out = StringBuffer('$settings|${_n(t0)}|${_n(t1)}|blur:${p.main.motionBlur}');
    final media = <String>{};

    void walk(Composition c, double a, double b, int depth) {
      if (depth > kMaxPrecompDepth) return;
      final byId = {for (final l in c.layers) l.id: l};
      final head = canon(c.toJson()..removeWhere((k, _) => _unseen.contains(k)));
      out.write('|comp:$head|${_n(a)}|${_n(b)}');
      // Layers in view, then every layer one of those names (parent, matte, camera target…).
      final use = <String>{
        for (final l in c.layers)
          if (l.visible && l.type != LayerType.audio && l.end >= a - 0.2 && l.start <= b + 0.2) l.id,
      };
      final texts = <String, String>{};
      String jsonOf(String id) => texts[id] ??= canon(byId[id]!.toJson()..removeWhere((k, _) => _unseen.contains(k)));
      final names = RegExp(r'"((?:[^"\\]|\\.)*)"');
      final queue = [...use];
      void refs(String json) {
        for (final m in names.allMatches(json)) {
          final id = m.group(1)!;
          if (byId.containsKey(id) && use.add(id)) queue.add(id);
        }
      }

      refs(head);
      while (queue.isNotEmpty) {
        refs(jsonOf(queue.removeLast()));
      }
      for (final l in c.layers) {
        if (!use.contains(l.id)) continue;
        out.write('|${jsonOf(l.id)}');
        final m = p.media[l.mediaId];
        if (m != null && media.add(m.id)) out.write('|file:${m.id}:${m.path}:${stamp?.call(m.path) ?? ''}');
        if (l.type != LayerType.comp) continue;
        final child = Precomp.childOf(p, l);
        if (child == null) continue;
        double at(double t) => l.sourceIn + (t - l.start) * l.speed;
        final x = at(math.max(a, l.start)), y = at(math.min(b, l.end));
        l.loop ? walk(child, 0, child.duration, depth + 1) : walk(child, math.min(x, y), math.max(x, y), depth + 1);
      }
    }

    walk(p.main, t0, t1, 0);
    return out.toString();
  }

  /// JSON with sorted keys and one way to write a number (100, 100.0 and
  /// 100.00000001 are the same), so saving and opening again changes nothing.
  static String canon(Object? v) {
    if (v is num) return _n(v);
    if (v is Map) {
      final keys = [for (final k in v.keys) '$k']..sort();
      return '{${[for (final k in keys) if (v[k] != null) '${jsonEncode(k)}:${canon(v[k])}'].join(',')}}';
    }
    if (v is Iterable) return '[${v.map(canon).join(',')}]';
    return jsonEncode(v);
  }

  static String _n(num v) {
    final r = v.toStringAsFixed(4);
    return r == '-0.0000' ? '0.0000' : r;
  }
}
