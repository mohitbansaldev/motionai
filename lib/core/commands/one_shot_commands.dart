import 'dart:math' as math;

import 'package:vector_math/vector_math_64.dart';

import '../engine/evaluator.dart';
import '../model/camera.dart';
import '../model/layer.dart';
import '../model/project.dart';
import '../presets/scene3d.dart';
import 'edit_commands.dart';

/// win-56: `build_shot`: a whole shot in ONE command. It only does the maths;
/// every choice (what, where, how far, which move, when the focus changes) is
/// given with the command, so no two shots look alike.
///
/// {"op":"build_shot","start":0,"duration":5,
///  "camera":[{"t":0,"position":[960,540,-2667],"poi":[960,540,0],"ease":"ease_in_out"},{"t":5,…}],
///  "floor_y":900,
///  "layers":[{"layer":"man","at":[700,820],"height":520,"on_floor":true},
///            {"layer":"plate","at":[960,540],"distance":4200,"cover":true},
///            {"layer":"wire","at":[960,540],"distance":600,"width":2300}],
///  "focus":[{"t":0,"layer":"wire"},{"t":2,"layer":"man"}],"aperture":12}
///
/// Sizes and places are what is SEEN in the first frame of the shot (px).
class OneShotCommands {
  static const ops = ['build_shot'];

  static double? _n(Map m, String k) {
    final v = m[k];
    if (v == null) return null;
    if (v is num) return v.toDouble();
    throw CommandError('build_shot: "$k" must be a number');
  }

  static List<double> _v(Object? v, int n, String what) {
    if (v is! List || v.length < n || v.any((e) => e is! num)) throw CommandError('build_shot: $what must be $n numbers');
    return [for (final e in v.take(n)) (e as num).toDouble()];
  }

  static List<Map> _maps(Object? v, String what) {
    if (v == null) return const [];
    if (v is! List || v.any((e) => e is! Map)) throw CommandError('build_shot: "$what" must be a list of objects');
    return v.cast<Map>();
  }

  static void run(Project p, Map<String, dynamic> c, double now, CommandResult r, void Function(Map<String, dynamic>) exec) {
    final comp = p.editComp;
    final t0 = _n(c, 'start') ?? now;
    final dur = _n(c, 'duration') ?? math.max(comp.frameDuration * 2, comp.duration - t0);
    if (dur < comp.frameDuration * 2) throw CommandError('build_shot: "duration" is too short');
    final end = t0 + dur;

    // ------------------------------------------------------------- camera
    final keys = _maps(c['camera'], 'camera');
    if (comp.camera.mode != CameraMode.threeD) Scene3D.homeCamera(comp, t0);
    if (keys.isNotEmpty) {
      for (final k in const [CamProps.position, CamProps.poi, CamProps.zoom, CamProps.roll]) {
        Scene3D.clearRange(comp.camera.prop(k), t0, end);
      }
      for (final k in keys) {
        final t = t0 + (_n(k, 't') ?? 0);
        void set(String prop, Object? value) {
          if (value == null) return;
          exec({'op': 'set_keyframe', 'target': 'camera', 'prop': prop, 'time': t, 'value': value, if (k['ease'] != null) 'ease': k['ease']});
        }

        set('position', k['position'] == null ? null : _v(k['position'], 3, 'camera "position"'));
        set('poi', k['poi'] == null ? null : _v(k['poi'], 3, 'camera "poi"'));
        set('zoom', _n(k, 'zoom'));
        set('roll', _n(k, 'roll'));
      }
    }
    final cam = Evaluator.camera3D(comp, t0);
    Vector3 ray(double sx, double sy) => cam.forward + cam.right * ((sx - cam.cx) / cam.zoom) + cam.down * ((sy - cam.cy) / cam.zoom);

    // ------------------------------------------------------------- layers
    final floor = _n(c, 'floor_y');
    final placed = <String>[];
    for (final m in _maps(c['layers'], 'layers')) {
      final id = '${m['layer'] ?? ''}';
      if (comp.layerById(id) == null && m['media'] != null) {
        final asset = p.media['${m['media']}'];
        if (asset == null) throw CommandError('build_shot: no media "${m['media']}"');
        exec({'op': 'add_layer', 'type': asset.type.name, 'id': id, 'name': '${m['name'] ?? asset.name}', 'media': asset.id, 'fit': 'none', 'start': t0, 'duration': dur});
        r.createdIds.add(id);
      }
      final l = comp.layerById(id);
      if (l == null) throw CommandError('build_shot: no layer "$id". Layers: ${comp.layers.map((x) => x.id).join(', ')}');
      if (l.width <= 0 || l.height <= 0) throw CommandError('build_shot: "$id" has no size');
      final at = m['at'] == null ? [comp.width / 2, comp.height / 2] : _v(m['at'], 2, '"at" of $id');
      final stand = m['on_floor'] == true || m['stand'] == true; // "at" = the feet
      final dir = ray(at[0], at[1]);

      double depth; // along the view axis
      if (m['on_floor'] == true) {
        if (floor == null) throw CommandError('build_shot: "$id" is on_floor, but there is no "floor_y"');
        // Where the line through the feet meets the floor.
        final k = (floor - cam.position.y) / dir.y;
        if (!k.isFinite || k <= 0) {
          throw CommandError('build_shot: the floor (y $floor) is not in view at "at" of $id: move "at" down, or the camera up');
        }
        depth = k;
      } else {
        depth = _n(m, 'distance') ?? (_n(m, 'z') == null ? cam.zoom : (_n(m, 'z')! - cam.position.z) / dir.z);
      }
      if (depth < Scene3D.minClearance) throw CommandError('build_shot: "$id" would be ${depth.round()} px from the camera (at least ${Scene3D.minClearance.round()})');

      // Seen size → scale.
      final wantH = _n(m, 'height'), wantW = _n(m, 'width');
      final own = l.prop(Props.scale).valueAt(t0);
      var s = wantH != null
          ? wantH * depth / cam.zoom / l.height
          : wantW != null
              ? wantW * depth / cam.zoom / l.width
              : own[0] / 100 * depth / cam.zoom; // as large as it looks flat
      if (s <= 0) throw CommandError('build_shot: the size of "$id" must be above 0');

      exec({'op': 'update_layer', 'layer': id, 'is3d': true});
      final feet = cam.position + dir * depth;
      void write(double scale) {
        final centre = stand ? Vector3(feet.x, feet.y - l.height * scale / 2, feet.z) : feet;
        for (final (prop, v) in [
          (Props.anchor, [l.width / 2, l.height / 2, 0.0]),
          (Props.position, [centre.x, centre.y, centre.z]),
          (Props.scale, [scale * 100, scale * 100, 100.0]),
          if (m['face'] == true) (Props.rotation, _facing(cam)),
        ]) {
          l.prop(prop)
            ..keyframes.clear()
            ..staticValue = v;
        }
      }

      write(s);
      if (m['cover'] == true) {
        // Large enough that no edge shows during the whole move.
        var need = 1.0;
        for (var i = 0; i <= 24; i++) {
          final t = math.min(t0 + dur * i / 24, end - 1e-4);
          if (l.isActiveAt(t)) need = math.max(need, Scene3D.coverScale(comp, l, t));
        }
        if (need > 1.0005) {
          s *= need * 1.01;
          write(s);
          r.log.add('$id: ×${need.toStringAsFixed(2)} so no edge shows during the move');
        }
      }
      placed.add(id);
      r.log.add('$id: ${depth.round()} px away, scale ${(s * 100).toStringAsFixed(1)} %${m['on_floor'] == true ? ', feet on the floor' : ''}');
    }

    // -------------------------------------------------------------- focus
    final focus = _maps(c['focus'], 'focus');
    if (focus.isNotEmpty) {
      Scene3D.clearRange(comp.camera.prop(CamProps.focus), t0, end);
      for (final k in focus) {
        final t = t0 + (_n(k, 't') ?? 0);
        final id = '${k['layer'] ?? ''}';
        final l = comp.layerById(id);
        if (l == null) throw CommandError('build_shot: focus on "$id": no such layer');
        final b = Scene3D.worldBox(comp, l, t);
        if (b == null) throw CommandError('build_shot: focus on "$id": not in view at ${t.toStringAsFixed(2)} s');
        exec({
          'op': 'set_keyframe', 'target': 'camera', 'prop': 'focus', 'time': t,
          'value': Evaluator.camera3D(comp, t).depthOf(b.center), 'ease': k['ease'] ?? 'ease_in_out',
        });
      }
    }
    final ap = _n(c, 'aperture');
    if (ap != null || focus.isNotEmpty) exec({'op': 'set_property', 'target': 'camera', 'prop': 'aperture', 'value': ap ?? 8});

    // ------------------------------------------------- too close anywhere?
    var near = double.infinity, when = t0;
    for (var i = 0; i <= 48; i++) {
      final t = math.min(t0 + dur * i / 48, end - 1e-4);
      final d = Scene3D.nearestLayerDistance(comp, t);
      if (d < near) {
        near = d;
        when = t;
      }
    }
    if (near < Scene3D.minClearance) {
      r.log.add('WARNING: at ${when.toStringAsFixed(2)} s the camera is only ${near.round()} px from a layer (it passes through it)');
    }
    r.log.add('Shot ${t0.toStringAsFixed(2)}–${end.toStringAsFixed(2)} s: ${placed.length} layers placed');
  }

  /// Rotation that turns a layer to the camera (x, y).
  static List<double> _facing(Camera3DState cam) {
    final f = cam.forward;
    final yaw = math.atan2(f.x, f.z), pitch = -math.atan2(f.y, math.sqrt(f.x * f.x + f.z * f.z));
    return [pitch * 180 / math.pi, yaw * 180 / math.pi, 0];
  }
}

