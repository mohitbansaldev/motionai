import 'dart:math' as math;

import 'package:vector_math/vector_math_64.dart';

import '../engine/evaluator.dart';
import '../model/anim_prop.dart';
import '../model/easing.dart';
import '../model/effects_catalog.dart';
import '../model/layer.dart';
import '../model/project.dart';
import 'scene3d.dart';

/// v4-scene3d: lights for 2.5D scenes built from flat layers.
///
/// A light is a 3D null layer that carries extra animatable props
/// (`light_kind`, `light_color`, `light_intensity`, `light_falloff`,
/// `light_cone`, `light_target`, `light_shadow`), so it is saved with the
/// project, can be moved / parented / keyframed like any layer and needs no
/// new model fields.
///
/// Nothing here renders. [relight] bakes the lights into things the
/// renderer already draws:
///  - a `grade` effect "<layer>_lit" on every 3D layer (gain per channel from
///    the angle and distance of each light to the layer's plane);
///  - a soft screen-blended pool "<plane>__pool_<light>" where a spot light
///    hits a large plane (a wall, floor or backdrop);
///  - a `shadow` effect "<layer>_cast" on each cut-out, offset and softened
///    by where the key light throws it onto the layer behind.
/// Everything is sampled over time when a light or a layer moves.
class LightState {
  final String id;
  final String kind;
  final Vector3 pos;

  /// Unit direction a spot light points in.
  final Vector3 axis;

  /// Colour, 0..1 per channel.
  final List<double> rgb;

  /// 1 = 100 %.
  final double intensity;

  /// Distance (px) where the light has dropped to half; 0 = no falloff.
  final double falloff;

  /// Full cone angle of a spot light, degrees.
  final double cone;
  final bool shadows;

  LightState({
    required this.id,
    required this.kind,
    required this.pos,
    required this.axis,
    required this.rgb,
    required this.intensity,
    required this.falloff,
    required this.cone,
    required this.shadows,
  });
}

/// The plane of a 3D layer at one moment.
class LayerPlane {
  final Vector3 center;

  /// Unit normal, on the camera's side.
  final Vector3 normal;

  /// Unit directions of the layer's X and Y axes in the world.
  final Vector3 ux, uy;

  /// World px per layer px along X and Y.
  final double sx, sy;
  LayerPlane(this.center, this.normal, this.ux, this.uy, this.sx, this.sy);
}

class SceneLights {
  static const kinds = ['point', 'spot', 'ambient'];

  static const kindProp = 'light_kind';
  static const colorProp = 'light_color';
  static const intensityProp = 'light_intensity';
  static const falloffProp = 'light_falloff';
  static const coneProp = 'light_cone';
  static const targetProp = 'light_target';
  static const shadowProp = 'light_shadow';

  /// Marks layers made by v4-scene3d ops that take no light and cast no
  /// shadow (light pools, dust planes, light shafts).
  static const helperProp = 'scene3d_helper';

  /// Marks a spot pool (rebuilt by every [relight]).
  static const poolProp = 'scene3d_pool';

  /// Light every layer gets when the scene has no ambient light.
  static const double defaultAmbient = 0.4;

  static bool isLight(Layer l) => l.type == LayerType.nullObject && l.props.containsKey(kindProp);
  static bool isHelper(Layer l) => l.props.containsKey(helperProp);
  static void markHelper(Layer l) => l.props[helperProp] = AnimProp([1]);

  static String kindOf(Layer l) {
    final v = l.props[kindProp]?.staticValue[0] ?? 0.0;
    final i = v.round().clamp(0, kinds.length - 1);
    return kinds[i];
  }

  static String litId(Layer l) => '${l.id}_lit';
  static String castId(Layer l) => '${l.id}_cast';

  // ------------------------------------------------------------------ maths

  /// 1 at the light, 0.5 at [falloff] px, inverse-square beyond (1 when [falloff] is 0).
  static double attenuation(double dist, double falloff) {
    if (falloff <= 0) return 1;
    final k = dist / falloff;
    return 1 / (1 + k * k);
  }

  /// 1 inside the cone, soft edge over the outer quarter, 0 outside.
  /// [dir] is the unit direction light → point, [axis] the unit spot direction.
  static double coneFactor(Vector3 dir, Vector3 axis, double coneDeg) {
    final cosA = dir.dot(axis).clamp(-1.0, 1.0).toDouble();
    final ang = math.acos(cosA) * 180 / math.pi;
    final half = coneDeg / 2;
    final inner = half * 0.75;
    if (ang <= inner) return 1;
    if (ang >= half) return 0;
    final k = (half - ang) / (half - inner);
    return k * k * (3 - 2 * k);
  }

  /// Direct light (0..1 before intensity) from [l] on a point [p] of a plane
  /// with unit normal [n] (on the lit side). Half-Lambert, so a cut-out
  /// turned away from the light dims instead of going black.
  static double direct(LightState l, Vector3 p, Vector3 n) {
    final d = p - l.pos;
    final dist = d.length;
    if (dist < 1e-6) return 1;
    final dir = d / dist;
    final ndl = -dir.dot(n);
    if (ndl <= 0) return 0;
    var k = (0.25 + 0.75 * ndl) * attenuation(dist, l.falloff);
    if (l.kind == 'spot') k *= coneFactor(dir, l.axis, l.cone);
    return k;
  }

  /// Light per channel reaching [p] (1 = the layer's own colours). Without an
  /// ambient light every layer gets [defaultAmbient]. [spots] false leaves
  /// spot lights out (planes that show the spot as a pool instead).
  static List<double> illumination(List<LightState> lights, Vector3 p, Vector3 n, {bool spots = true}) {
    var hasAmbient = false;
    final out = [0.0, 0.0, 0.0];
    for (final l in lights) {
      double k;
      if (l.kind == 'ambient') {
        hasAmbient = true;
        k = l.intensity;
      } else {
        if (l.kind == 'spot' && !spots) continue;
        k = l.intensity * direct(l, p, n);
      }
      for (int i = 0; i < 3; i++) {
        out[i] += l.rgb[i] * k;
      }
    }
    if (!hasAmbient) {
      for (int i = 0; i < 3; i++) {
        out[i] += defaultAmbient;
      }
    }
    return out;
  }

  // ------------------------------------------------------------------ state

  static LightState? stateAt(Composition comp, Layer l, double t, [Map<String, Matrix4>? cache]) {
    if (!isLight(l) || !l.isActiveAt(t)) return null;
    double s(String k, double d) => l.props[k]?.valueAt(t)[0] ?? d;
    final a = l.prop(Props.anchor).valueAt(t);
    final pos = Evaluator.worldMatrix(comp, l, t, cache).transformed3(Vector3(a[0], a[1], a[2]));
    final c = l.props[colorProp]?.valueAt(t) ?? const <double>[255, 255, 255];
    final tg = l.props[targetProp]?.valueAt(t);
    var axis = tg == null || tg.length < 3 ? Vector3(0, 0, 1) : Vector3(tg[0], tg[1], tg[2]) - pos;
    if (axis.length < 1e-6) axis = Vector3(0, 0, 1);
    axis.normalize();
    return LightState(
      id: l.id,
      kind: kindOf(l),
      pos: pos,
      axis: axis,
      rgb: [for (int i = 0; i < 3; i++) ((i < c.length ? c[i] : 255.0) / 255).clamp(0.0, 1.0).toDouble()],
      intensity: math.max(0.0, s(intensityProp, 100)) / 100,
      falloff: math.max(0.0, s(falloffProp, 0)),
      cone: s(coneProp, 60).clamp(1.0, 179.0).toDouble(),
      shadows: s(shadowProp, 1) > 0.5,
    );
  }

  static List<LightState> lightsAt(Composition comp, double t, [Map<String, Matrix4>? cache]) {
    final out = <LightState>[];
    for (final l in comp.layers) {
      final s = stateAt(comp, l, t, cache);
      if (s != null) out.add(s);
    }
    return out;
  }

  static LayerPlane? planeOf(Composition comp, Layer l, double t, Vector3 camPos, [Map<String, Matrix4>? cache]) {
    final w = Evaluator.worldMatrix(comp, l, t, cache);
    final o = w.transformed3(Vector3.zero());
    final ux = w.transformed3(Vector3(1, 0, 0)) - o;
    final uy = w.transformed3(Vector3(0, 1, 0)) - o;
    final sx = ux.length, sy = uy.length;
    if (sx < 1e-9 || sy < 1e-9) return null;
    var n = ux.cross(uy);
    if (n.length < 1e-12) return null;
    n.normalize();
    final c = w.transformed3(Vector3(l.width / 2, l.height / 2, 0));
    if (n.dot(camPos - c) < 0) n = -n;
    return LayerPlane(c, n, ux / sx, uy / sy, sx, sy);
  }

  /// Layers that take light: visual 3D layers that are not helpers.
  static bool takesLight(Layer l) => l.is3D && Scene3D.isVisual(l) && !l.adjustment && !isHelper(l);

  /// A wall / floor / backdrop: covers at least 45 % of the frame at [t].
  static bool isLargePlane(Composition comp, Layer l, double t) {
    if (l.type == LayerType.text) return false;
    final b = Scene3D.screenBox(comp, [l], t);
    if (b == null) return false;
    final w = comp.width, h = comp.height;
    final ix = math.min(w, b[2]) - math.max(0.0, b[0]), iy = math.min(h, b[3]) - math.max(0.0, b[1]);
    if (ix <= 0 || iy <= 0) return false;
    return ix * iy >= w * h * 0.45;
  }

  static bool _moves(Composition comp, Layer l) {
    var cur = l;
    for (int i = 0; i < 16; i++) {
      for (final k in const [Props.position, Props.scale, Props.rotation, Props.anchor]) {
        if (cur.prop(k).isAnimated) return true;
      }
      if (cur.path != null && (cur.props[Props.pathProgress]?.isAnimated ?? false)) return true;
      final pid = cur.parentId;
      final p = pid == null ? null : comp.layerById(pid);
      if (p == null || p.id == cur.id) break;
      cur = p;
    }
    return false;
  }

  static bool _lightChanges(Composition comp, Layer l) {
    if (l.start > 1e-6 || l.end < comp.duration - 1e-6) return true;
    for (final p in l.props.values) {
      if (p.isAnimated) return true;
    }
    return _moves(comp, l);
  }

  /// Sample times over the life of [l]: one when nothing changes.
  static List<double> _times(Composition comp, Layer l, bool animated) {
    final a = math.max(0.0, l.start);
    final b = math.max(a, math.min(l.end, comp.duration));
    if (!animated || b - a < comp.frameDuration * 2) return [a];
    final step = math.max(math.max(comp.frameDuration * 2, 0.1), (b - a) / 400);
    final out = <double>[];
    for (var t = a; t < b - step * 0.5; t += step) {
      out.add(t);
    }
    out.add(b - 1e-3);
    return out;
  }

  static double _r1(double v) => (v * 10).roundToDouble() / 10;

  /// Static value when every sample is the same, else linear keyframes.
  static void _bake(AnimProp p, List<double> times, List<List<double>> vals) {
    p.keyframes.clear();
    var same = true;
    for (final v in vals) {
      for (int i = 0; i < v.length; i++) {
        if ((v[i] - vals.first[i]).abs() > 0.05) same = false;
      }
    }
    if (same || times.length < 2) {
      p.staticValue = List.of(vals.first);
      return;
    }
    p.staticValue = List.of(vals.first);
    for (int i = 0; i < times.length; i++) {
      p.keyframes.add(Keyframe(times[i], vals[i], easing: Easing.linear));
    }
  }

  static Effect _effect(Layer l, String type, String id, {bool early = false}) {
    final old = l.effectById(id);
    if (old != null && old.type == type) return old;
    if (old != null) l.effects.remove(old);
    final fx = EffectsCatalog.create(type, id);
    if (early) {
      final at = l.effects.indexWhere((e) => e.type != 'chroma_key' && e.type != 'contact_shadow');
      l.effects.insert(at < 0 ? l.effects.length : at, fx);
    } else {
      l.effects.add(fx);
    }
    return fx;
  }

  // ---------------------------------------------------------------- relight

  /// Gain (R, G, B %) of the `grade` that lights [l] at [t].
  static List<double> gainAt(Composition comp, Layer l, double t, {bool spots = true}) {
    final cache = <String, Matrix4>{};
    final cam = Evaluator.camera3D(comp, t);
    final pl = planeOf(comp, l, t, cam.position, cache);
    if (pl == null) return [100.0, 100.0, 100.0];
    final ls = lightsAt(comp, t, cache);
    if (ls.isEmpty) return [100.0, 100.0, 100.0]; // every light is off at this moment
    final il = illumination(ls, pl.center, pl.normal, spots: spots);
    return [for (final v in il) _r1((v * 100).clamp(5.0, 200.0).toDouble())];
  }

  /// Where spot [light] hits the plane of [l] at [t]:
  /// [x, y (layer px), radius (layer px), strength 0..100], or null.
  static List<double>? poolAt(Composition comp, Layer l, Layer light, double t) {
    final cache = <String, Matrix4>{};
    final s = stateAt(comp, light, t, cache);
    if (s == null || s.kind != 'spot' || !l.isActiveAt(t)) return null;
    final cam = Evaluator.camera3D(comp, t);
    final pl = planeOf(comp, l, t, cam.position, cache);
    if (pl == null) return null;
    final den = s.axis.dot(pl.normal);
    if (den > -1e-3) return null; // pointing away from (or along) the lit side
    final k = (pl.center - s.pos).dot(pl.normal) / den;
    if (k <= 1) return null;
    final hit = s.pos + s.axis * k;
    final rel = hit - pl.center;
    final x = l.width / 2 + rel.dot(pl.ux) / pl.sx;
    final y = l.height / 2 + rel.dot(pl.uy) / pl.sy;
    final maxR = math.max(l.width, l.height) * 2;
    final r = (k * math.tan(s.cone * math.pi / 360) / pl.sx).clamp(4.0, math.max(8.0, maxR)).toDouble();
    final strength = (s.intensity * attenuation(k, s.falloff) * (0.25 + 0.75 * -den) * 60).clamp(0.0, 100.0).toDouble();
    return [x, y, r, strength];
  }

  /// Drop-shadow params [distance, angle°, blur, opacity] that put the shadow
  /// of cut-out [a] where [key] throws it onto the nearest layer behind, or
  /// null when it falls on nothing.
  static List<double>? castAt(Composition comp, Layer a, List<Layer> receivers, LightState key, double t) {
    if (!a.isActiveAt(t)) return null;
    final cache = <String, Matrix4>{};
    final cam = Evaluator.camera3D(comp, t);
    final pa = planeOf(comp, a, t, cam.position, cache);
    if (pa == null) return null;
    final ray = pa.center - key.pos;
    final len = ray.length;
    if (len < 1e-6) return null;
    final dir = ray / len;
    if (key.kind == 'spot' && coneFactor(dir, key.axis, key.cone) <= 0) return null;
    final da = cam.depthOf(pa.center);
    final rootA = Scene3D.rootOf(comp, a).id;
    var best = double.infinity;
    Vector3? hit;
    var db = 0.0;
    for (final b in receivers) {
      if (b.id == a.id || !b.isActiveAt(t)) continue;
      if (Scene3D.rootOf(comp, b).id == rootA) continue;
      final pb = planeOf(comp, b, t, cam.position, cache);
      if (pb == null) continue;
      final den = dir.dot(pb.normal);
      if (den.abs() < 1e-6) continue;
      final s = (pb.center - pa.center).dot(pb.normal) / den;
      if (s <= 1 || s >= best) continue;
      final h = pa.center + dir * s;
      final dh = cam.depthOf(h);
      if (dh <= da) continue; // the receiver must be behind the cut-out
      final rel = h - pb.center;
      final lx = rel.dot(pb.ux) / pb.sx, ly = rel.dot(pb.uy) / pb.sy;
      if (lx.abs() > b.width * 0.75 || ly.abs() > b.height * 0.75) continue;
      best = s;
      hit = h;
      db = dh;
    }
    if (hit == null) return null;
    // Drawn in the cut-out's own plane: shrink the offset by the depth ratio
    // so it lands on screen where the real shadow would.
    final ratio = db > 1 ? (da / db).clamp(0.05, 1.5).toDouble() : 1.0;
    final o = hit - pa.center;
    final dx = o.dot(pa.ux) / pa.sx * ratio, dy = o.dot(pa.uy) / pa.sy * ratio;
    final dist = math.min(300.0, math.sqrt(dx * dx + dy * dy));
    var ang = math.atan2(dy, dx) * 180 / math.pi;
    if (ang < 0) ang += 360;
    final blur = (6 + best / pa.sx * 0.06).clamp(4.0, 80.0).toDouble();
    final op = (55 * math.min(1.0, key.intensity) / (1 + best / 2500)).clamp(0.0, 80.0).toDouble();
    return [_r1(dist), _r1(ang), _r1(blur), _r1(op)];
  }

  /// Re-bakes every light of [comp] into grades, spot pools and cast
  /// shadows (and removes them all when there is no light left).
  /// Returns the number of layers lit.
  static int relight(Composition comp, {List<String>? log}) {
    comp.layers.removeWhere((l) => l.props.containsKey(poolProp));
    final lights = comp.layers.where(isLight).toList();
    if (lights.isEmpty) {
      for (final l in comp.layers) {
        l.effects.removeWhere((e) => e.id == litId(l) || e.id == castId(l));
      }
      return 0;
    }
    final lightsChange = lights.any((l) => _lightChanges(comp, l));
    final targets = comp.layers.where(takesLight).toList();
    final spots = lights.where((l) => kindOf(l) == 'spot').toList();

    // Key light for cast shadows: the strongest point / spot that casts.
    Layer? keyLayer;
    var keyI = -1.0;
    for (final l in lights) {
      if (kindOf(l) == 'ambient') continue;
      if ((l.props[shadowProp]?.staticValue[0] ?? 1.0) <= 0.5) continue;
      final i = l.props[intensityProp]?.staticValue[0] ?? 100.0;
      if (i > keyI) {
        keyI = i;
        keyLayer = l;
      }
    }

    var pools = 0, shadows = 0;
    // v4-fix: a frame-sized cut-out PNG (transparent around the person) also
    // passes isLargePlane. An image standing in front of another large plane
    // is a cut-out, not a wall: no spot pool on it (that painted a glowing
    // disc over the person), and it casts a shadow instead.
    final largeAt = <String, bool>{};
    for (final l in targets) {
      largeAt[l.id] = isLargePlane(comp, l, _times(comp, l, false).first);
    }
    bool backdrop(Layer l, double t) {
      if (!(largeAt[l.id] ?? false)) return false;
      if (l.type != LayerType.image) return true;
      final cam = Evaluator.camera3D(comp, t);
      final cache = <String, Matrix4>{};
      final pl = planeOf(comp, l, t, cam.position, cache);
      if (pl == null) return true;
      final dl = cam.depthOf(pl.center);
      final root = Scene3D.rootOf(comp, l).id;
      for (final m in targets) {
        if (m.id == l.id || !(largeAt[m.id] ?? false) || !m.isActiveAt(t)) continue;
        if (Scene3D.rootOf(comp, m).id == root) continue;
        final pm = planeOf(comp, m, t, cam.position, cache);
        if (pm != null && cam.depthOf(pm.center) > dl + 1) return false;
      }
      return true;
    }

    for (final l in targets) {
      final times = _times(comp, l, lightsChange || _moves(comp, l));
      final large = backdrop(l, times.first);
      final poolLights = large ? spots : const <Layer>[];

      final lit = _effect(l, 'grade', litId(l), early: true);
      _bake(lit.params['gain']!, times, [for (final t in times) gainAt(comp, l, t, spots: poolLights.isEmpty)]);

      for (final sl in poolLights) {
        if (_addPool(comp, l, sl, times)) pools++;
      }

      // Cast shadow of a cut-out onto the layer behind it.
      List<List<double>>? cast;
      if (!large && keyLayer != null) {
        final key = keyLayer;
        final raw = <List<double>?>[];
        var any = false;
        for (final t in times) {
          final ks = stateAt(comp, key, t);
          final v = ks == null ? null : castAt(comp, l, targets, ks, t);
          if (v != null) any = true;
          raw.add(v);
        }
        if (any) {
          // Hold the last direction while the shadow is off; keep the angle continuous.
          var last = raw.firstWhere((v) => v != null)!;
          cast = [];
          for (final v in raw) {
            if (v == null) {
              cast.add([last[0], last[1], last[2], 0.0]);
              continue;
            }
            var ang = v[1];
            while (ang - last[1] > 180) {
              ang -= 360;
            }
            while (ang - last[1] < -180) {
              ang += 360;
            }
            last = [v[0], ang, v[2], v[3]];
            cast.add(last);
          }
        }
      }
      if (cast == null) {
        l.effects.removeWhere((e) => e.id == castId(l));
      } else {
        final fx = _effect(l, 'shadow', castId(l));
        const keys = ['distance', 'angle', 'blur', 'opacity'];
        for (int i = 0; i < keys.length; i++) {
          _bake(fx.params[keys[i]]!, times, [for (final v in cast) [v[i]]]);
        }
        shadows++;
      }
    }
    log?.add('Lit ${targets.length} layer(s) with ${lights.length} light(s)'
        '${pools > 0 ? ', $pools spot pool(s)' : ''}${shadows > 0 ? ', $shadows cast shadow(s)' : ''}');
    return targets.length;
  }

  /// Adds the pool of spot [light] on large plane [l]. False when the spot never hits it.
  static bool _addPool(Composition comp, Layer l, Layer light, List<double> times) {
    final raw = [for (final t in times) poolAt(comp, l, light, t)];
    List<double>? first;
    for (final v in raw) {
      if (v != null) {
        first = v;
        break;
      }
    }
    if (first == null) return false;
    final r0 = first[2];
    final c = light.props[colorProp]?.staticValue ?? const <double>[255, 255, 255];
    int ch(int i) => (i < c.length ? c[i] : 255.0).round().clamp(0, 255);
    final pool = Layer(
      id: '${l.id}__pool_${light.id}',
      name: 'Light pool (${light.name})',
      type: LayerType.shape,
      start: l.start,
      duration: l.duration,
      width: r0 * 2,
      height: r0 * 2,
      is3D: true,
      parentId: l.id,
      blendMode: 'screen',
      shape: ShapeData(kind: 'ellipse', fill: 0xFF000000 | (ch(0) << 16) | (ch(1) << 8) | ch(2)),
    );
    pool.props[poolProp] = AnimProp([1]);
    markHelper(pool);
    final pos = <List<double>>[], scale = <List<double>>[], op = <List<double>>[];
    var last = first;
    for (final v in raw) {
      if (v != null) last = v;
      final s = _r1(last[2] / r0 * 100);
      // One px in front of the plane so it always paints over it.
      pos.add([_r1(last[0]), _r1(last[1]), -1.0]);
      scale.add([s, s, 100.0]);
      op.add([v == null ? 0.0 : _r1(v[3])]);
    }
    _bake(pool.prop(Props.position), times, pos);
    _bake(pool.prop(Props.scale), times, scale);
    _bake(pool.prop(Props.opacity), times, op);
    final soft = EffectsCatalog.create('blur', '${pool.id}_soft');
    soft.params['amount']!.staticValue = [(r0 * 0.6).clamp(20.0, 200.0).roundToDouble()];
    pool.effects.add(soft);
    final at = comp.indexOf(l.id);
    comp.layers.insert(at < 0 ? 0 : at, pool);
    return true;
  }
}
