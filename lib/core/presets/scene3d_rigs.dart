import 'dart:math' as math;

import 'package:vector_math/vector_math_64.dart';

import '../engine/evaluator.dart';
import '../model/anim_prop.dart';
import '../model/camera.dart';
import '../model/easing.dart';
import '../model/layer.dart';
import '../model/project.dart';
import 'realism.dart';
import 'scene3d.dart';

/// One stop of a `camera_path`.
class PathPoint {
  final double time;
  final Vector3 pos;
  final Vector3 look;

  /// Easing of the segment that arrives here (null = glide through).
  final Easing? ease;

  /// Camera zoom (px) here; null = unchanged.
  final double? zoom;
  PathPoint(this.time, this.pos, this.look, {this.ease, this.zoom});
}

/// v4-scene3d: camera rigs as one-op presets on the 3D camera (After
/// Effects style: orbit null, dolly, crane / jib, handheld) and
/// `camera_path`, one continuous take through several sets.
///
/// Every rig writes dense linear keyframes on the camera's position and
/// point of interest along the exact curve (arc, spline), eased as a whole,
/// so the motion never stops between the keys.
class CameraRigs {
  static Vector3 vec(List<double> l) => Vector3(l[0], l.length > 1 ? l[1] : 0, l.length > 2 ? l[2] : 0);
  static List<double> list(Vector3 v) => [v.x, v.y, v.z];

  static void ensure3D(Composition comp, double start, List<String>? log) {
    if (comp.camera.mode == CameraMode.threeD) return;
    Scene3D.homeCamera(comp, start);
    log?.add('Camera switched to 3D (run make_3d first so the layers have depth)');
  }

  /// What a rig aims at: a layer's centre, a world point [x, y, z?] or the
  /// camera's current point of interest.
  static Vector3 targetPoint(Composition comp, double t, {String? target, List<double>? point}) {
    if (target != null) {
      final l = comp.layerById(target);
      if (l == null) {
        throw ArgumentError('No layer "$target". Layers: ${comp.layers.map((l) => l.id).join(', ')}');
      }
      final b = Scene3D.worldBox(comp, l, t);
      if (b != null) return b.center;
    }
    if (point != null && point.length >= 2) return vec(point);
    return vec(comp.camera.prop(CamProps.poi).valueAt(t));
  }

  static double _smooth(double x) {
    final k = x.clamp(0.0, 1.0).toDouble();
    return k * k * (3 - 2 * k);
  }

  /// [p] turned by [a] radians around the vertical axis through [c].
  static Vector3 turn(Vector3 p, Vector3 c, double a) {
    final rx = p.x - c.x, rz = p.z - c.z;
    final cs = math.cos(a), sn = math.sin(a);
    return Vector3(c.x + rx * cs - rz * sn, p.y, c.z + rx * sn + rz * cs);
  }

  // ------------------------------------------------------------ backgrounds

  /// 3D layers that fill the whole frame at [t] (before a move is written).
  static List<Layer> fullFrameLayers(Composition comp, double t) {
    final w = comp.width, h = comp.height;
    final out = <Layer>[];
    for (final it in Evaluator.evaluate(comp, t)) {
      if (!it.layer.is3D) continue;
      final q = it.corners();
      final inside = <List<double>>[
        [1.0, 1.0],
        [w - 1, 1.0],
        [w - 1, h - 1],
        [1.0, h - 1],
      ].every((p) => pointInQuad(Vector2(p[0], p[1]), q));
      if (inside) out.add(it.layer);
    }
    return out;
  }

  /// Grows [bgs] so the move between [start] and [end] shows no empty edge.
  static void growBackgrounds(Composition comp, List<Layer> bgs, double start, double end, List<String>? log) {
    final dur = end - start;
    for (final l in bgs) {
      var need = 1.0;
      for (int i = 0; i <= 24; i++) {
        final t = math.min(start + dur * i / 24, end - 1e-4);
        if (!l.isActiveAt(t)) continue;
        need = math.max(need, Scene3D.coverScale(comp, l, t));
      }
      if (need > 1.0005) {
        final s = math.min(need * 1.01, 3.0);
        final p = l.prop(Props.scale);
        p.staticValue = [p.staticValue[0] * s, p.staticValue[1] * s, p.staticValue[2]];
        for (final k in p.keyframes) {
          k.value = [k.value[0] * s, k.value[1] * s, k.value[2]];
        }
        log?.add('${l.name} scaled ×${s.toStringAsFixed(2)} so the move shows no empty edges');
      }
    }
  }

  /// Notes when the camera comes closer than the safe distance to a layer.
  static void clearanceNote(Composition comp, String op, double start, double end, List<String>? log) {
    if (log == null) return;
    var m = double.infinity;
    for (int i = 0; i <= 32; i++) {
      final t = math.min(start + (end - start) * i / 32, end - 1e-4);
      m = math.min(m, Scene3D.nearestLayerDistance(comp, t));
    }
    if (m < Scene3D.minClearance) {
      log.add('$op: the camera passes ${m.round()} px from a layer (under ${Scene3D.minClearance.round()} px a layer is cut by the lens): move the path or the layer');
    }
  }

  // ---------------------------------------------------------------- writing

  /// Writes position + point of interest (and zoom when [zoom] is given) as
  /// linear keys along [at] (eased progress 0..1 → position, aim).
  static void _sample(Composition comp, double start, double dur, Easing ease, (Vector3, Vector3) Function(double e) at,
      {double Function(double e)? zoom}) {
    final rig = comp.camera;
    final end = start + dur;
    final pp = rig.prop(CamProps.position), qp = rig.prop(CamProps.poi), zp = rig.prop(CamProps.zoom);
    Scene3D.clearRange(pp, start, end);
    Scene3D.clearRange(qp, start, end);
    if (zoom != null) Scene3D.clearRange(zp, start, end);
    final n = (dur * 12).ceil().clamp(8, 240);
    for (int i = 0; i <= n; i++) {
      final u = i / n;
      final t = start + dur * u;
      final e = ease.transform(u);
      final (pos, poi) = at(e);
      if (i == 0) {
        Scene3D.cutKey(pp, t, list(pos), comp.frameDuration, easing: Easing.linear);
        Scene3D.cutKey(qp, t, list(poi), comp.frameDuration, easing: Easing.linear);
        if (zoom != null) Scene3D.cutKey(zp, t, [zoom(e)], comp.frameDuration, easing: Easing.linear);
      } else {
        pp.setKeyframe(t, list(pos), easing: Easing.linear);
        qp.setKeyframe(t, list(poi), easing: Easing.linear);
        if (zoom != null) zp.setKeyframe(t, [zoom(e)], easing: Easing.linear);
      }
    }
  }

  static double _span(Composition comp, double duration) => math.max(duration, comp.frameDuration * 2);

  // -------------------------------------------------------------- orbit_rig

  /// The camera circles the target on a level arc. [angle] degrees in total
  /// (+ = to the right); [centered] splits it around the current view (the
  /// move then starts with a cut), else it starts where the camera is.
  /// [lift] px the camera rises, [push] 0..1 of the radius it closes in.
  static String orbit(Composition comp,
      {String? target,
      List<double>? point,
      required double start,
      required double duration,
      double angle = 30,
      bool centered = false,
      double lift = 0,
      double push = 0.08,
      Easing? ease,
      List<String>? log}) {
    ensure3D(comp, start, log);
    final dur = _span(comp, duration);
    final rig = comp.camera;
    final tc = targetPoint(comp, start, target: target, point: point);
    final p0 = vec(rig.prop(CamProps.position).valueAt(start));
    final q0 = vec(rig.prop(CamProps.poi).valueAt(start));
    final theta = angle.clamp(-360.0, 360.0).toDouble() * math.pi / 180;
    final k = push.clamp(-2.0, 0.9).toDouble();
    final bgs = fullFrameLayers(comp, start);
    _sample(comp, start, dur, ease ?? Easing.easyEase, (e) {
      final a = centered ? theta * (e - 0.5) : theta * e;
      final turned = turn(p0, tc, a);
      final pos = tc + (turned - tc) * (1 - k * e) + Vector3(0, -lift * e, 0);
      final poi = centered ? tc : q0 + (tc - q0) * _smooth(e * 2.5);
      return (pos, poi);
    });
    growBackgrounds(comp, bgs, start, start + dur, log);
    clearanceNote(comp, 'orbit_rig', start, start + dur, log);
    if (angle.abs() > 70) log?.add('orbit_rig: beyond about 70° flat layers turn edge-on; keep wide orbits for room sets');
    return 'Orbit ${angle.round()}° around ${target ?? 'the aim point'}, ${start.toStringAsFixed(2)}–${(start + dur).toStringAsFixed(2)} s';
  }

  // -------------------------------------------------------------- dolly_rig

  /// The camera travels toward the target ([distance] px, or [to] 0..1 of the
  /// way), optionally sliding sideways by [truck] px. [dollyZoom] changes the
  /// zoom against the travel so the target keeps its size while the
  /// background stretches (the "vertigo" shot).
  static String dolly(Composition comp,
      {String? target,
      List<double>? point,
      required double start,
      required double duration,
      double? distance,
      double to = 0.5,
      double truck = 0,
      bool dollyZoom = false,
      Easing? ease,
      List<String>? log}) {
    ensure3D(comp, start, log);
    final dur = _span(comp, duration);
    final rig = comp.camera;
    final cam = Evaluator.camera3D(comp, start);
    final tc = targetPoint(comp, start, target: target, point: point);
    final p0 = vec(rig.prop(CamProps.position).valueAt(start));
    final q0 = vec(rig.prop(CamProps.poi).valueAt(start));
    final z0 = rig.prop(CamProps.zoom).scalarAt(start);
    var dir = tc - p0;
    final d0 = dir.length;
    if (d0 < Scene3D.minClearance * 2) {
      throw ArgumentError('dolly_rig: the camera is already at the target (give another "target" or "point")');
    }
    dir = dir / d0;
    final maxIn = d0 - Scene3D.minClearance * 3;
    var travel = distance ?? to.clamp(-4.0, 1.0).toDouble() * d0;
    if (travel > maxIn) {
      travel = maxIn;
      log?.add('dolly_rig: stops ${(Scene3D.minClearance * 3).round()} px in front of the target');
    }
    final side = cam.right * truck;
    final bgs = fullFrameLayers(comp, start);
    Vector3 posAt(double e) => p0 + dir * (travel * e) + side * e;
    _sample(
      comp,
      start,
      dur,
      ease ?? Easing.easyEase,
      (e) => (posAt(e), q0 + (tc - q0) * _smooth(e * 2.5) + side * e),
      zoom: dollyZoom ? (double e) => math.max(1.0, z0 * (tc - posAt(e)).length / d0) : null,
    );
    growBackgrounds(comp, bgs, start, start + dur, log);
    clearanceNote(comp, 'dolly_rig', start, start + dur, log);
    return 'Dolly ${travel >= 0 ? 'in' : 'out'} ${travel.abs().round()} px${dollyZoom ? ' with dolly zoom' : ''}, '
        '${start.toStringAsFixed(2)}–${(start + dur).toStringAsFixed(2)} s';
  }

  // -------------------------------------------------------------- crane_rig

  /// The camera rises by [height] px (negative = sinks) on a jib: [swing]
  /// degrees around the target and [reach] px toward it while it goes.
  /// [level] keeps the aim level (it rises with the camera) instead of
  /// tilting down to hold the target.
  static String crane(Composition comp,
      {String? target,
      List<double>? point,
      required double start,
      required double duration,
      double? height,
      double swing = 0,
      double reach = 0,
      bool level = false,
      Easing? ease,
      List<String>? log}) {
    ensure3D(comp, start, log);
    final dur = _span(comp, duration);
    final rig = comp.camera;
    final tc = targetPoint(comp, start, target: target, point: point);
    final p0 = vec(rig.prop(CamProps.position).valueAt(start));
    final q0 = vec(rig.prop(CamProps.poi).valueAt(start));
    final rise = height ?? comp.height * 0.35;
    final theta = swing.clamp(-180.0, 180.0).toDouble() * math.pi / 180;
    var flat = Vector3(tc.x - p0.x, 0, tc.z - p0.z);
    final fl = flat.length;
    flat = fl < 1e-6 ? Vector3(0, 0, 1) : flat / fl;
    final maxReach = math.max(0.0, fl - Scene3D.minClearance * 3);
    final fwd = math.min(reach, maxReach);
    final bgs = fullFrameLayers(comp, start);
    _sample(comp, start, dur, ease ?? Easing.easyEase, (e) {
      final up = Vector3(0, -rise * e, 0);
      final pos = turn(p0, tc, theta * e) + up + flat * (fwd * e);
      final poi = level ? q0 + up : q0 + (tc - q0) * _smooth(e * 2.5);
      return (pos, poi);
    });
    growBackgrounds(comp, bgs, start, start + dur, log);
    clearanceNote(comp, 'crane_rig', start, start + dur, log);
    return 'Crane ${rise >= 0 ? 'up' : 'down'} ${rise.abs().round()} px, ${start.toStringAsFixed(2)}–${(start + dur).toStringAsFixed(2)} s';
  }

  // --------------------------------------------------------------- handheld

  /// Pan / tilt / roll (degrees) of the hand-held operator at [t] seconds
  /// for a [seed]: smooth, never repeats, identical on every run.
  static List<double> handheldAt(double t, int seed, {double speed = 1}) {
    final x = t * speed;
    double n(double f, int s) => Realism.noise(x * f, seed * 31 + s) * 0.7 + Realism.noise(x * f * 2.3 + 3.1, seed * 31 + s + 11) * 0.3;
    return [n(0.8, 1), n(0.9, 2), n(0.6, 3)];
  }

  /// Seeded hand-held camera: breathing pan / tilt / roll baked as keys on
  /// the camera's X/Y/Z Rotation, so it rides on top of any other move
  /// (position and point of interest are not touched). [amount] 0..100.
  static String handheld(Composition comp,
      {required double start,
      required double duration,
      double amount = 35,
      double speed = 1,
      int seed = 1,
      bool roll = true,
      List<String>? log}) {
    if (comp.camera.mode == CameraMode.twoD) {
      throw ArgumentError('handheld works on the 3D camera (run make_3d first); for the 2D camera use camera_shake {style: "handheld"}');
    }
    ensure3D(comp, start, log);
    final dur = _span(comp, duration);
    final end = start + dur;
    final rig = comp.camera;
    final rp = rig.props.putIfAbsent(CamProps.rotation, () => AnimProp([0, 0, 0]));
    final base = rp.copy();
    Scene3D.clearRange(rp, start, end);
    final a = amount.clamp(0.0, 200.0).toDouble() / 100;
    final ramp = math.min(0.4, dur * 0.25);
    final step = math.max(math.max(comp.frameDuration, 1 / 15), dur / 1200);
    final n = math.max(2, (dur / step).ceil());
    for (int i = 0; i <= n; i++) {
      final t = i == n ? end : start + step * i;
      final env = _smooth((t - start) / ramp) * _smooth((end - t) / ramp);
      final h = handheldAt(t, seed, speed: speed);
      final b = base.valueAt(t);
      rp.setKeyframe(
        t,
        [b[0] + h[1] * 1.1 * a * env, b[1] + h[0] * 1.3 * a * env, b[2] + (roll ? h[2] * 0.5 * a * env : 0.0)],
        easing: Easing.linear,
      );
    }
    return 'Handheld camera (seed $seed) ${start.toStringAsFixed(2)}–${end.toStringAsFixed(2)} s';
  }

  // ------------------------------------------------------------ camera_path

  static Vector3 _hermite(Vector3 p0, Vector3 m0, Vector3 p1, Vector3 m1, double dt, double u) {
    final u2 = u * u, u3 = u2 * u;
    return p0 * (2 * u3 - 3 * u2 + 1) + m0 * ((u3 - 2 * u2 + u) * dt) + p1 * (-2 * u3 + 3 * u2) + m1 * ((u3 - u2) * dt);
  }

  /// Velocities for a smooth pass through [pts]: at rest at both ends,
  /// (next − previous) / time in between.
  static List<Vector3> _tangents(List<Vector3> pts, List<double> times) {
    final n = pts.length;
    return [
      for (int i = 0; i < n; i++)
        i == 0 || i == n - 1 ? Vector3.zero() : (pts[i + 1] - pts[i - 1]) / (times[i + 1] - times[i - 1]),
    ];
  }

  static Vector3 _splineAt(List<Vector3> pts, List<Vector3> tan, List<double> times, List<Easing?> eases, double t) {
    final n = pts.length;
    if (t <= times.first) return pts.first.clone();
    if (t >= times.last) return pts.last.clone();
    var i = 0;
    while (i < n - 2 && t > times[i + 1]) {
      i++;
    }
    final dt = times[i + 1] - times[i];
    var u = (t - times[i]) / dt;
    final e = eases[i + 1];
    if (e != null) u = e.transform(u);
    return _hermite(pts[i], tan[i], pts[i + 1], tan[i + 1], dt, u);
  }

  /// One continuous take through [points] (two or more, by time). The
  /// camera glides through the middle points without stopping; the aim runs
  /// ahead of the position by [overlap] (0..0.6 of a segment), so the turn to
  /// the next set overlaps the travel and the two never start or stop
  /// together. Two equal points in a row (a hold) become a slow push-in.
  static String path(Composition comp, List<PathPoint> points, {double overlap = 0.25, List<String>? log}) {
    if (points.length < 2) throw ArgumentError('camera_path needs at least two points');
    final pts = [...points]..sort((a, b) => a.time.compareTo(b.time));
    final fd = comp.frameDuration;
    for (int i = 1; i < pts.length; i++) {
      if (pts[i].time - pts[i - 1].time < fd * 2) {
        throw ArgumentError('camera_path: points ${i - 1} and $i are less than two frames apart in "time"');
      }
    }
    final start = pts.first.time, end = pts.last.time;
    ensure3D(comp, start, log);
    final rig = comp.camera;
    final times = [for (final p in pts) p.time];
    final pos = [for (final p in pts) p.pos.clone()];
    final look = [for (final p in pts) p.look.clone()];
    final eases = [for (final p in pts) p.ease];
    // No dead holds: an unchanged point drifts 3 % toward what it looks at.
    for (int i = 1; i < pts.length; i++) {
      if ((pos[i] - pos[i - 1]).length < 1 && (look[i] - look[i - 1]).length < 1) {
        pos[i] = pos[i] + (look[i] - pos[i]) * 0.03;
        log?.add('camera_path: the hold between points ${i - 1} and $i became a slow push-in');
      }
    }
    final pTan = _tangents(pos, times), qTan = _tangents(look, times);
    final hasZoom = pts.any((p) => p.zoom != null);
    final zooms = <double>[];
    var z = rig.prop(CamProps.zoom).scalarAt(start);
    for (final p in pts) {
      z = p.zoom ?? z;
      zooms.add(math.max(1.0, z));
    }
    final zPts = [for (final v in zooms) Vector3(v, 0, 0)];
    final zTan = _tangents(zPts, times);

    final lead = overlap.clamp(0.0, 0.6).toDouble() * (end - start) / (pts.length - 1);
    final firstSeg = times[1] - times[0];
    final bgs = fullFrameLayers(comp, start);

    final pp = rig.prop(CamProps.position), qp = rig.prop(CamProps.poi), zp = rig.prop(CamProps.zoom);
    Scene3D.clearRange(pp, start, end);
    Scene3D.clearRange(qp, start, end);
    if (hasZoom) Scene3D.clearRange(zp, start, end);
    final step = math.max(math.max(fd * 2, 1 / 12), (end - start) / 600);
    final n = math.max(2, ((end - start) / step).ceil());
    for (int i = 0; i <= n; i++) {
      final t = i == n ? end : start + step * i;
      final p = _splineAt(pos, pTan, times, eases, t);
      // The aim leads: nothing at the first frame, the full lead from the first stop on.
      final tq = math.min(end, t + lead * _smooth((t - start) / firstSeg));
      final q = _splineAt(look, qTan, times, eases, tq);
      if (i == 0) {
        Scene3D.cutKey(pp, t, list(p), fd, easing: Easing.linear);
        Scene3D.cutKey(qp, t, list(q), fd, easing: Easing.linear);
        if (hasZoom) Scene3D.cutKey(zp, t, [zooms.first], fd, easing: Easing.linear);
      } else {
        pp.setKeyframe(t, list(p), easing: Easing.linear);
        qp.setKeyframe(t, list(q), easing: Easing.linear);
        if (hasZoom) zp.setKeyframe(t, [math.max(1.0, _splineAt(zPts, zTan, times, eases, t).x)], easing: Easing.linear);
      }
    }
    growBackgrounds(comp, bgs, start, end, log);
    clearanceNote(comp, 'camera_path', start, end, log);
    return 'Camera path through ${pts.length} points, ${start.toStringAsFixed(2)}–${end.toStringAsFixed(2)} s '
        '(aim leads by ${lead.toStringAsFixed(2)} s)';
  }
}
