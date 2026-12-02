import 'dart:math' as math;

import 'package:vector_math/vector_math_64.dart';

import '../model/anim_prop.dart';
import '../model/camera.dart';
import '../model/easing.dart';
import '../model/effects_catalog.dart';
import '../model/layer.dart';
import '../model/project.dart';
import '../presets/motion_presets.dart';
import '../presets/scene3d.dart';
import '../presets/scene3d_lights.dart';
import '../presets/scene3d_rigs.dart';
import 'edit_commands.dart';

/// v4-scene3d — After Effects / Magnates Media style 2.5D scenes from flat
/// layers (no depth-estimation models). Called from [EditCommands] through
/// one hook.
///
///  add_light / update_light / remove_light / relight   point, spot and ambient lights
///  set_fog                                              depth fog (the comp's existing fog)
///  light_shafts                                         light rays on a plane in depth
///  depth_dust                                           floating dust on several depth planes
///  orbit_rig / dolly_rig / crane_rig / handheld         camera rigs
///  camera_path                                          one continuous take through several sets
///  import_layered                                       PNG layers → a ready 2.5D stack
///  extrude_text                                         extruded text + bevel highlight + reflection sweep
class Scene3dCommands {
  static const ops = [
    'add_light', 'update_light', 'remove_light', 'relight',
    'set_fog', 'light_shafts', 'depth_dust',
    'orbit_rig', 'dolly_rig', 'crane_rig', 'handheld', 'camera_path',
    'import_layered', 'extrude_text',
  ];

  /// Name prefix (before the first "_", "-" or space) → depth band and its
  /// place in the stack (higher = closer to the viewer).
  static const prefixBands = <String, (String, int)>{
    'bg': ('sky', 0),
    'background': ('sky', 0),
    'sky': ('sky', 0),
    'back': ('sky', 0),
    'far': ('far', 1),
    'distant': ('far', 1),
    'mid': ('mid', 2),
    'middle': ('mid', 2),
    'main': ('mid', 2),
    'char': ('mid', 3),
    'character': ('mid', 3),
    'person': ('mid', 3),
    'subject': ('mid', 3),
    'prop': ('near', 4),
    'object': ('near', 4),
    'near': ('near', 4),
    'fg': ('front', 5),
    'foreground': ('front', 5),
    'front': ('front', 5),
  };

  static void run(Project project, Map<String, dynamic> c, double now, CommandResult r,
      void Function(Map<String, dynamic>) exec) {
    final comp = project.editComp;
    try {
      switch (c['op']) {
        case 'add_light':
          _addLight(comp, c, r);
          break;
        case 'update_light':
          _updateLight(comp, c, r);
          break;
        case 'remove_light':
          _removeLight(comp, c, r);
          break;
        case 'relight':
          if (SceneLights.relight(comp, log: r.log) == 0) r.log.add('relight: no lights in this comp (add_light first)');
          break;
        case 'set_fog':
          _setFog(comp, c, r);
          break;
        case 'light_shafts':
          _lightShafts(comp, c, r);
          break;
        case 'depth_dust':
          _depthDust(comp, c, r);
          break;
        case 'orbit_rig':
        case 'dolly_rig':
        case 'crane_rig':
        case 'handheld':
          _rig(comp, c, now, r);
          break;
        case 'camera_path':
          _cameraPath(comp, c, r);
          break;
        case 'import_layered':
          _importLayered(project, c, now, r, exec);
          break;
        case 'extrude_text':
          _extrudeText(comp, c, r);
          break;
      }
    } on ArgumentError catch (e) {
      throw CommandError('${c['op']}: ${e.message}');
    }
  }

  // ---------------------------------------------------------------- helpers

  static double? _optNum(Map c, String k) {
    final v = c[k];
    if (v == null) return null;
    if (v is num) return v.toDouble();
    throw CommandError('"$k" must be a number');
  }

  static double _n(Map c, String k, double d) => _optNum(c, k) ?? d;

  static List<double>? _optVec(Map c, String k) {
    final v = c[k];
    if (v == null) return null;
    if (v is List && v.isNotEmpty && v.every((e) => e is num)) return [for (final e in v) (e as num).toDouble()];
    throw CommandError('"$k" must be a list of numbers');
  }

  /// "#RRGGBB" or [r, g, b] (0..255) → [r, g, b].
  static List<double> _rgb(dynamic v, String k) {
    if (v is List && v.length >= 3 && v.every((e) => e is num)) {
      return [for (int i = 0; i < 3; i++) (v[i] as num).toDouble().clamp(0.0, 255.0).toDouble()];
    }
    if (v is String) {
      final s = v.trim().replaceFirst('#', '').replaceFirst('0x', '');
      final n = int.tryParse(s, radix: 16);
      if (n != null && (s.length == 6 || s.length == 8)) {
        return [((n >> 16) & 0xFF).toDouble(), ((n >> 8) & 0xFF).toDouble(), (n & 0xFF).toDouble()];
      }
    }
    throw CommandError('Bad "$k" (use "#RRGGBB" or [r, g, b])');
  }

  static int _argb(List<double> rgb) => 0xFF000000 | (rgb[0].round() << 16) | (rgb[1].round() << 8) | rgb[2].round();

  static Easing? _ease(dynamic e) {
    if (e == null) return null;
    try {
      return Easing.fromJson(e);
    } on FormatException catch (ex) {
      throw CommandError('${ex.message}. Use linear, ease_in, ease_out, easy_ease or a bezier');
    }
  }

  static Layer _layer(Composition comp, dynamic id, String what) {
    if (id is! String) throw CommandError('Missing "$what" (a layer id)');
    final l = comp.layerById(id);
    if (l == null) throw CommandError('No layer "$id". Layers: ${comp.layers.map((l) => '${l.id} (${l.name})').join(', ')}');
    return l;
  }

  static String _newId(Composition comp, Map c, String base) {
    final given = c['id'];
    if (given is String && given.isNotEmpty) {
      if (comp.layerById(given) != null) throw CommandError('Layer id "$given" already exists');
      return given;
    }
    for (int i = 1; i < 1000; i++) {
      final id = '${base}_$i';
      if (comp.layerById(id) == null) return id;
    }
    return Ids.next(base);
  }

  /// Depth as a multiple of the home camera distance: a number or a band name.
  static double _depthFactor(dynamic v, String k) {
    if (v is num) return v.toDouble().clamp(0.2, 8.0).toDouble();
    if (v is String && Scene3D.bands.contains(v)) return Scene3D.bandFactor(v);
    throw CommandError('"$k" is a band (${Scene3D.bands.join(', ')}) or a number (1 = the mid plane, 2 = twice as far)');
  }

  /// Index that keeps a new 3D layer in the same depth-sorted group as the
  /// rest of the 3D set (just above the topmost 3D layer).
  static int _index3D(Composition comp) {
    final i = comp.layers.indexWhere((l) => l.is3D && Scene3D.isVisual(l));
    return i < 0 ? 0 : i;
  }

  // ----------------------------------------------------------------- lights

  static int _kind(dynamic v) {
    final k = '${v ?? 'point'}'.toLowerCase();
    final i = SceneLights.kinds.indexOf(k);
    if (i < 0) throw CommandError('Light kind must be one of ${SceneLights.kinds.join(', ')} (got "$k")');
    return i;
  }

  /// A world point from [x, y, z] or a layer id (its centre at [t]).
  static List<double> _aim(Composition comp, dynamic v, double t, String k) {
    if (v is String) {
      final b = Scene3D.worldBox(comp, _layer(comp, v, k), t);
      if (b != null) return [b.center.x, b.center.y, b.center.z];
    }
    if (v is List && v.length >= 2 && v.every((e) => e is num)) {
      return [(v[0] as num).toDouble(), (v[1] as num).toDouble(), v.length > 2 ? (v[2] as num).toDouble() : 0.0];
    }
    throw CommandError('"$k" must be [x, y, z] or a layer id');
  }

  static void _addLight(Composition comp, Map<String, dynamic> c, CommandResult r) {
    final kind = _kind(c['kind'] ?? c['type']);
    final id = _newId(comp, c, 'light');
    final z0 = Scene3D.homeZoom(comp);
    final w = comp.width, h = comp.height;
    final start = _n(c, 'start', 0);
    final l = Layer(
      id: id,
      name: c['name'] is String ? c['name'] as String : 'Light: ${SceneLights.kinds[kind]}',
      type: LayerType.nullObject,
      start: start,
      duration: math.max(comp.frameDuration, _optNum(c, 'duration') ?? comp.duration - start),
      width: 100,
      height: 100,
      is3D: true,
    );
    final pos = _optVec(c, 'position') ?? [w * 0.3, h * 0.2, -z0 * 0.5];
    l.prop(Props.position).staticValue = [pos[0], pos.length > 1 ? pos[1] : h * 0.2, pos.length > 2 ? pos[2] : -z0 * 0.5];
    l.props[SceneLights.kindProp] = AnimProp([kind.toDouble()]);
    l.props[SceneLights.colorProp] = AnimProp(c['color'] == null ? <double>[255, 244, 229] : _rgb(c['color'], 'color'));
    l.props[SceneLights.intensityProp] = AnimProp([_n(c, 'intensity', 100).clamp(0.0, 400.0).toDouble()]);
    l.props[SceneLights.falloffProp] = AnimProp([math.max(0.0, _n(c, 'falloff', kind == 2 ? 0.0 : z0))]);
    l.props[SceneLights.coneProp] = AnimProp([_n(c, 'cone', 50).clamp(1.0, 179.0).toDouble()]);
    l.props[SceneLights.targetProp] =
        AnimProp(c['target'] == null ? <double>[w / 2, h / 2, 0] : _aim(comp, c['target'], start, 'target'));
    l.props[SceneLights.shadowProp] = AnimProp([c['shadows'] == false ? 0.0 : 1.0]);
    comp.layers.insert(0, l);
    r.createdIds.add(id);
    r.log.add('Added ${l.name} ($id)');
    if (c['relight'] != false) SceneLights.relight(comp, log: r.log);
    if (!comp.layers.any(SceneLights.takesLight)) r.log.add('No 3D layers to light yet: run make_3d, then relight');
  }

  static Layer _light(Composition comp, dynamic id) {
    final l = _layer(comp, id, 'light');
    if (!SceneLights.isLight(l)) {
      final all = comp.layers.where(SceneLights.isLight).map((l) => l.id).join(', ');
      throw CommandError('"${l.id}" is not a light. Lights: ${all.isEmpty ? '(none)' : all}');
    }
    return l;
  }

  static void _updateLight(Composition comp, Map<String, dynamic> c, CommandResult r) {
    final l = _light(comp, c['light'] ?? c['layer']);
    final time = _optNum(c, 'time');
    final ease = _ease(c['ease']);
    void put(String key, List<double> v) {
      final p = l.props[key];
      if (p == null) return;
      if (time != null) {
        p.setKeyframe(time, v, easing: ease);
      } else {
        p.setValue(l.start, v);
      }
    }

    if (c['kind'] != null) l.props[SceneLights.kindProp] = AnimProp([_kind(c['kind']).toDouble()]);
    final pos = _optVec(c, 'position');
    if (pos != null) {
      final cur = l.prop(Props.position).valueAt(time ?? l.start);
      put(Props.position, [pos[0], pos.length > 1 ? pos[1] : cur[1], pos.length > 2 ? pos[2] : cur[2]]);
    }
    if (c['color'] != null) put(SceneLights.colorProp, _rgb(c['color'], 'color'));
    if (c['intensity'] != null) put(SceneLights.intensityProp, [_n(c, 'intensity', 100).clamp(0.0, 400.0).toDouble()]);
    if (c['falloff'] != null) put(SceneLights.falloffProp, [math.max(0.0, _n(c, 'falloff', 0))]);
    if (c['cone'] != null) put(SceneLights.coneProp, [_n(c, 'cone', 50).clamp(1.0, 179.0).toDouble()]);
    if (c['target'] != null) put(SceneLights.targetProp, _aim(comp, c['target'], time ?? l.start, 'target'));
    if (c['shadows'] != null) l.props[SceneLights.shadowProp] = AnimProp([c['shadows'] == false ? 0.0 : 1.0]);
    if (c['name'] is String) l.name = c['name'] as String;
    if (c['relight'] != false) SceneLights.relight(comp, log: r.log);
  }

  static void _removeLight(Composition comp, Map<String, dynamic> c, CommandResult r) {
    if (c['all'] == true) {
      final n = comp.layers.where(SceneLights.isLight).length;
      comp.layers.removeWhere(SceneLights.isLight);
      r.log.add('Removed $n light(s)');
    } else {
      final l = _light(comp, c['light'] ?? c['layer']);
      comp.layers.remove(l);
      for (final o in comp.layers) {
        if (o.parentId == l.id) o.parentId = null;
      }
      r.log.add('Removed ${l.name}');
    }
    SceneLights.relight(comp, log: r.log);
  }

  // -------------------------------------------------------------------- fog

  /// Depth fog = the comp's own fog (`set_comp {fog}`), with distances that
  /// may be given as depth bands and an option to tint make_3d's haze to match.
  static void _setFog(Composition comp, Map<String, dynamic> c, CommandResult r) {
    if (c['enabled'] == false || c['density'] == 0) {
      comp.fog = null;
      r.log.add('Fog off');
      return;
    }
    final z0 = Scene3D.homeZoom(comp);
    double dist(String k, double d) {
      final v = c[k];
      if (v == null) return d;
      if (v is num) return math.max(0.0, v.toDouble());
      return _depthFactor(v, k) * z0;
    }

    final cur = comp.fog;
    final near = dist('near', cur != null ? cur[0] : z0);
    final far = math.max(near + 1, dist('far', cur != null ? cur[1] : z0 * 4));
    final density = _n(c, 'density', cur != null ? cur[2] : 55.0).clamp(0.0, 100.0).toDouble();
    comp.fog = [near, far, density];
    List<double>? rgb;
    if (c['color'] != null) {
      rgb = _rgb(c['color'], 'color');
      comp.fogColor = _argb(rgb);
    }
    var hazed = 0;
    if (c['haze'] == true) {
      final col = rgb ??
          [((comp.fogColor >> 16) & 0xFF).toDouble(), ((comp.fogColor >> 8) & 0xFF).toDouble(), (comp.fogColor & 0xFF).toDouble()];
      for (final l in comp.layers) {
        final fx = l.effectById('${l.id}_haze');
        if (fx == null || fx.type != 'haze') continue;
        fx.params['color']?.staticValue = List.of(col);
        hazed++;
      }
    }
    r.log.add('Fog ${near.round()}→${far.round()} px from the camera, ${density.round()} %'
        '${hazed > 0 ? ', haze of $hazed layer(s) tinted to match' : ''}');
    if (comp.camera.mode != CameraMode.threeD && !comp.layers.any((l) => l.is3D)) {
      r.log.add('Fog shows on 3D layers only (run make_3d)');
    }
  }

  // ------------------------------------------------------------ light shafts

  static void _lightShafts(Composition comp, Map<String, dynamic> c, CommandResult r) {
    final w = comp.width, h = comp.height, cx = w / 2, cy = h / 2;
    final z0 = Scene3D.homeZoom(comp);
    List<double> from;
    final fv = c['from'] ?? 'top_left';
    if (fv is String) {
      final named = <String, List<double>>{
        'top_left': [-w * 0.05, -h * 0.1],
        'top': [cx, -h * 0.15],
        'top_right': [w * 1.05, -h * 0.1],
        'left': [-w * 0.1, h * 0.3],
        'right': [w * 1.1, h * 0.3],
      }[fv];
      if (named == null) throw CommandError('"from" is [x, y] (comp px) or top_left, top, top_right, left, right');
      from = named;
    } else {
      final v = _optVec(c, 'from');
      if (v == null || v.length < 2) throw CommandError('"from" is [x, y] (comp px) or top_left, top, top_right, left, right');
      from = [v[0], v[1]];
    }
    // Default direction: from the source toward a point a little below the centre.
    final angle = _optNum(c, 'angle') ?? math.atan2(cy * 1.2 - from[1], cx - from[0]) * 180 / math.pi;
    final th = angle * math.pi / 180;
    final rgb = c['color'] == null ? <double>[255, 230, 170] : _rgb(c['color'], 'color');
    final amount = _n(c, 'amount', 45).clamp(0.0, 100.0).toDouble();
    final flat = c['flat'] == true;
    final k = flat ? 1.0 : _depthFactor(c['depth'] ?? 1.5, 'depth');
    final start = _n(c, 'start', 0);
    final id = _newId(comp, c, 'shafts');
    // A square plate: the rays painter puts its source 0.62 × diagonal behind
    // the plate centre, against the ray direction.
    final side = math.max(w, h) * 1.3;
    final back = side * math.sqrt2 * 0.62;
    final px = from[0] + math.cos(th) * back, py = from[1] + math.sin(th) * back;
    final l = Layer(
      id: id,
      name: 'Light shafts',
      type: LayerType.solid,
      start: start,
      duration: math.max(comp.frameDuration, _optNum(c, 'duration') ?? comp.duration - start),
      width: side,
      height: side,
      is3D: !flat,
      blendMode: 'screen',
      color: 0x00000000,
    );
    l.prop(Props.position).staticValue = flat ? <double>[px, py, 0] : <double>[cx + (px - cx) * k, cy + (py - cy) * k, (k - 1) * z0];
    l.prop(Props.scale).staticValue = [100 * k, 100 * k, 100];
    SceneLights.markHelper(l);
    final rays = EffectsCatalog.create('light_rays', '${id}_rays');
    rays.params['angle']!.staticValue = [angle];
    rays.params['amount']!.staticValue = [amount];
    rays.params['color']!.staticValue = rgb;
    l.effects.add(rays);
    // Soft edges so the plate never shows as a box when the camera moves.
    final m = MotionPresets.newMask(l, '${id}_soft');
    m.props['size']!.staticValue = [side * 0.82, side * 0.82];
    m.props['feather']!.staticValue = [side * 0.09];
    l.masks.add(m);
    comp.layers.insert(flat ? 0 : _index3D(comp), l);
    if (comp.duration < l.end) comp.duration = l.end;
    r.createdIds.add(id);
    r.log.add('Light shafts from [${from[0].round()}, ${from[1].round()}] at ${angle.round()}°'
        '${flat ? ' (flat overlay)' : ', ${k.toStringAsFixed(2)} × the home distance deep'}');
  }

  // ------------------------------------------------------------------- dust

  static void _depthDust(Composition comp, Map<String, dynamic> c, CommandResult r) {
    final w = comp.width, h = comp.height;
    final z0 = Scene3D.homeZoom(comp);
    final dv = c['depths'];
    final depths = <double>[];
    if (dv == null) {
      depths.addAll(const [1.15, 1.7, 2.8]);
    } else if (dv is List && dv.isNotEmpty && dv.length <= 6) {
      for (final v in dv) {
        depths.add(_depthFactor(v, 'depths'));
      }
    } else {
      throw CommandError('"depths" is a list of 1-6 bands or numbers (1 = the mid plane), e.g. [0.8, 1.4, 2.6]');
    }
    final amount = _n(c, 'amount', 35).clamp(0.0, 100.0).toDouble();
    final speed = _n(c, 'speed', 0.3).clamp(0.0, 5.0).toDouble();
    final rgb = c['color'] == null ? <double>[255, 244, 226] : _rgb(c['color'], 'color');
    final start = _n(c, 'start', 0);
    final dur = math.max(comp.frameDuration, _optNum(c, 'duration') ?? comp.duration - start);
    final base = _newId(comp, c, 'dust');
    final kind = kParticleKinds.indexOf('dust').toDouble();
    for (int i = 0; i < depths.length; i++) {
      final k = depths[i];
      // Near dust looks bigger, far dust finer; every plane overfills the
      // frame 1.6 × so a camera move never finds its edge.
      final mag = (1 / math.sqrt(k)).clamp(0.5, 1.6).toDouble();
      final id = depths.length == 1 ? base : '${base}_${i + 1}';
      if (comp.layerById(id) != null) throw CommandError('Layer id "$id" already exists');
      final l = Layer(
        id: id,
        name: 'Dust ${k.toStringAsFixed(2)}×',
        type: LayerType.solid,
        start: start,
        duration: dur,
        width: w * 1.6 / mag,
        height: h * 1.6 / mag,
        is3D: true,
        color: 0x00000000,
      );
      l.prop(Props.position).staticValue = [w / 2, h / 2, (k - 1) * z0];
      l.prop(Props.scale).staticValue = [100 * k * mag, 100 * k * mag, 100];
      SceneLights.markHelper(l);
      final fx = EffectsCatalog.create('particles', '${id}_p');
      fx.params['kind']!.staticValue = [kind];
      fx.params['amount']!.staticValue = [(amount * (0.7 + 0.3 * i / math.max(1, depths.length - 1))).clamp(0.0, 100.0).toDouble()];
      fx.params['speed']!.staticValue = [speed * mag];
      fx.params['color']!.staticValue = List.of(rgb);
      fx.params['direction']!.staticValue = [(i.isEven ? 1 : -1) * 12.0 * (i + 1)];
      l.effects.add(fx);
      comp.layers.insert(_index3D(comp), l);
      r.createdIds.add(id);
    }
    if (comp.duration < start + dur) comp.duration = start + dur;
    r.log.add('Dust on ${depths.length} depth plane(s): ${depths.map((d) => d.toStringAsFixed(2)).join(', ')} × the home distance');
    if (depths.any((d) => d < 1)) {
      r.log.add('Dust planes nearer than the mid plane limit how far camera_shot pushes in (the camera keeps clear of every layer)');
    }
  }

  // ------------------------------------------------------------ camera rigs

  static void _rig(Composition comp, Map<String, dynamic> c, double now, CommandResult r) {
    final op = '${c['op']}';
    final start = _optNum(c, 'start') ?? now;
    final dur = _n(c, 'duration', op == 'handheld' ? math.max(1.0, comp.duration - start) : 4.0);
    final target = c['target'] == null ? null : '${c['target']}';
    if (target != null) _layer(comp, target, 'target');
    final point = _optVec(c, 'point');
    final ease = _ease(c['ease']);
    final left = c['direction'] == 'left';
    final String msg;
    switch (op) {
      case 'orbit_rig':
        msg = CameraRigs.orbit(comp,
            target: target,
            point: point,
            start: start,
            duration: dur,
            angle: _n(c, 'angle', 30) * (left ? -1 : 1),
            centered: c['centered'] == true,
            lift: _n(c, 'lift', 0),
            push: _n(c, 'push', 0.08),
            ease: ease,
            log: r.log);
        break;
      case 'dolly_rig':
        msg = CameraRigs.dolly(comp,
            target: target,
            point: point,
            start: start,
            duration: dur,
            distance: _optNum(c, 'distance'),
            to: _n(c, 'to', 0.5),
            truck: _n(c, 'truck', 0) * (left ? -1 : 1),
            dollyZoom: c['dolly_zoom'] == true || c['vertigo'] == true,
            ease: ease,
            log: r.log);
        break;
      case 'crane_rig':
        final down = c['direction'] == 'down';
        final height = _optNum(c, 'height');
        msg = CameraRigs.crane(comp,
            target: target,
            point: point,
            start: start,
            duration: dur,
            height: height == null ? (down ? -comp.height * 0.35 : null) : (down ? -height.abs() : height),
            swing: _n(c, 'swing', 0) * (left ? -1 : 1),
            reach: _n(c, 'reach', 0),
            level: c['look'] == 'level' || c['level'] == true,
            ease: ease,
            log: r.log);
        break;
      default:
        var amount = _n(c, 'amount', 35);
        if (amount > 0 && amount <= 1) amount *= 100; // 0..1 also accepted
        msg = CameraRigs.handheld(comp,
            start: start,
            duration: dur,
            amount: amount,
            speed: _n(c, 'speed', 1).clamp(0.05, 5.0).toDouble(),
            seed: _n(c, 'seed', 1).round(),
            roll: c['roll'] != false,
            log: r.log);
    }
    final end = start + math.max(dur, comp.frameDuration * 2);
    if (end > comp.duration) comp.duration = end;
    r.log.add(msg);
  }

  static void _cameraPath(Composition comp, Map<String, dynamic> c, CommandResult r) {
    final raw = c['points'];
    if (raw is! List || raw.length < 2) {
      throw CommandError('camera_path needs "points": [{time, position: [x, y, z], look_at: [x, y, z] | layer id, ease?}, ...] (two or more)');
    }
    final rig = comp.camera;
    final pts = <PathPoint>[];
    Vector3? lastLook;
    for (int i = 0; i < raw.length; i++) {
      final e = raw[i];
      if (e is! Map) throw CommandError('camera_path points[$i] must be an object');
      final t = _optNum(e, 'time') ?? _optNum(e, 'at');
      if (t == null) throw CommandError('camera_path points[$i] needs "time" (seconds)');
      final lookV = e['look_at'] ?? e['target'];
      final Vector3 look;
      if (lookV != null) {
        look = CameraRigs.vec(_aim(comp, lookV, t, 'look_at'));
      } else if (lastLook != null) {
        look = lastLook;
      } else if (rig.mode == CameraMode.threeD) {
        look = CameraRigs.vec(rig.prop(CamProps.poi).valueAt(t));
      } else {
        look = Vector3(comp.width / 2, comp.height / 2, 0);
      }
      final pv = _optVec(e, 'position');
      Vector3 pos;
      if (pv != null) {
        if (pv.length < 3) throw CommandError('camera_path points[$i] "position" must be [x, y, z]');
        pos = CameraRigs.vec(pv);
      } else if (e['distance'] != null && lookV != null) {
        pos = Vector3(look.x, look.y, look.z - math.max(Scene3D.minClearance * 3, _n(e, 'distance', 0)));
      } else if (i == 0) {
        pos = rig.mode == CameraMode.threeD
            ? CameraRigs.vec(rig.prop(CamProps.position).valueAt(t))
            : Vector3(comp.width / 2, comp.height / 2, -Scene3D.homeZoom(comp));
      } else {
        throw CommandError('camera_path points[$i] needs "position": [x, y, z] (or "look_at" + "distance")');
      }
      double? zoom = _optNum(e, 'zoom');
      final lens = _optNum(e, 'lens_mm') ?? _optNum(e, 'lens');
      if (zoom == null && lens != null) zoom = zoomForLens(comp.width, lens.clamp(5.0, 1000.0).toDouble());
      pts.add(PathPoint(t, pos, look, ease: _ease(e['ease']), zoom: zoom));
      lastLook = look;
    }
    final msg = CameraRigs.path(comp, pts, overlap: _n(c, 'overlap', 0.25), log: r.log);
    var end = 0.0;
    for (final p in pts) {
      end = math.max(end, p.time);
    }
    if (end > comp.duration) comp.duration = end;
    r.log.add(msg);
  }

  // --------------------------------------------------------- import_layered

  /// Band and stack rank of a file name ("bg_sky.png" → sky), or null.
  static (String, int)? bandForName(String name, [Map<String, String> custom = const {}]) {
    var n = name.replaceAll('\\', '/');
    n = n.substring(n.lastIndexOf('/') + 1).toLowerCase();
    final m = RegExp(r'^([a-z]+)').firstMatch(n);
    if (m == null) return null;
    final prefix = m.group(1)!;
    final band = custom[prefix];
    if (band != null) return (band, const {'sky': 0, 'far': 1, 'mid': 2, 'near': 4, 'front': 5}[band] ?? 2);
    return prefixBands[prefix];
  }

  static void _importLayered(Project project, Map<String, dynamic> c, double now, CommandResult r,
      void Function(Map<String, dynamic>) exec) {
    final comp = project.editComp;
    final files = c['files'] ?? c['media'];
    if (files is! List || files.isEmpty) {
      throw CommandError('import_layered needs "files": [media ids of the PNG layers] (import them first with import_media)');
    }
    final custom = <String, String>{};
    final naming = c['naming'];
    if (naming is Map) {
      for (final e in naming.entries) {
        final b = '${e.value}';
        if (!Scene3D.bands.contains(b)) throw CommandError('naming: band "$b" is not one of ${Scene3D.bands.join(', ')}');
        custom['${e.key}'.toLowerCase().replaceAll(RegExp(r'[_\- ]+$'), '')] = b;
      }
    } else if (naming != null && naming != 'prefix') {
      throw CommandError('"naming" is "prefix" (bg_/mid_/char_/prop_/fg_ …) or a map {prefix: band}');
    }
    final assets = <MediaAsset>[];
    for (final f in files) {
      final m = project.media['$f'];
      if (m == null) {
        throw CommandError('import_layered: no media "$f". Available: ${project.media.values.map((m) => m.id).join(', ')}');
      }
      if (m.type != MediaType.image) throw CommandError('import_layered: "${m.id}" is ${m.type.name}, not an image');
      if (m.path.toLowerCase().endsWith('.psd')) {
        throw CommandError('import_layered: PSD files are not read. Export each layer as a PNG (File > Export > Layers to Files) and pass those');
      }
      if (assets.any((a) => a.id == m.id)) continue;
      assets.add(m);
    }
    // Far → near; files with the same rank keep the order they were given in.
    final rank = <String, int>{};
    final band = <String, String>{};
    final unknown = <String>[];
    for (final a in assets) {
      final b = bandForName(a.name.isNotEmpty ? a.name : a.path, custom);
      if (b == null) {
        rank[a.id] = 2;
        unknown.add(a.name);
      } else {
        rank[a.id] = b.$2;
        band[a.id] = b.$1;
      }
    }
    final order = List<int>.generate(assets.length, (i) => i)
      ..sort((x, y) {
        final d = rank[assets[x].id]!.compareTo(rank[assets[y].id]!);
        return d != 0 ? d : x.compareTo(y);
      });
    // One scale for every layer (they share the artwork's canvas).
    var mw = 1.0, mh = 1.0;
    for (final a in assets) {
      mw = math.max(mw, a.width);
      mh = math.max(mh, a.height);
    }
    final sx = comp.width / mw, sy = comp.height / mh;
    final s = (c['fit'] == 'contain' ? math.min(sx, sy) : math.max(sx, sy)) * 100;
    final start = _optNum(c, 'start') ?? now;
    final dur = _optNum(c, 'duration');
    final prefix = c['id_prefix'] is String ? c['id_prefix'] as String : '';
    final ids = <String>[];
    final bands = <String, String>{};
    for (final i in order) {
      final a = assets[i];
      var stem = (a.name.isNotEmpty ? a.name : a.id).toLowerCase().replaceAll(RegExp(r'\.[a-z0-9]+$'), '');
      stem = stem.replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
      if (stem.isEmpty) stem = a.id;
      var id = '$prefix$stem';
      for (int k = 2; comp.layerById(id) != null || ids.contains(id); k++) {
        id = '$prefix${stem}_$k';
      }
      exec({
        'op': 'add_layer', 'type': 'image', 'media': a.id, 'id': id, 'name': a.name.isNotEmpty ? a.name : id,
        'fit': 'none', 'scale': [s, s, 100], 'start': start, 'duration': ?dur,
      });
      ids.add(id);
      final b = band[a.id];
      if (b != null) bands[id] = b;
    }
    if (c['make_3d'] != false) {
      exec({
        'op': 'make_3d', 'layers': ids, 'bands': bands, 'start': start,
        'haze': ?c['haze'], 'contact_shadows': ?c['contact_shadows'],
      });
    }
    r.log.add('import_layered: ${ids.length} layer(s) stacked far → near: ${ids.join(', ')}');
    if (unknown.isNotEmpty) {
      r.log.add('No band prefix on ${unknown.join(', ')}: depth guessed from size and position '
          '(name files bg_/far_/mid_/char_/prop_/fg_ or give "naming": {prefix: band})');
    }
  }

  // ----------------------------------------------------------- extrude_text

  /// Direction the extruded edge runs in (see the text painters).
  static const _edgeX = 0.40998, _edgeY = 0.91209;

  /// A copy of text layer [l] that rides on it (same glyph positions).
  static Layer _textRider(Layer l, String id, String name, {double dx = 0, double dy = 0, double dz = 0}) {
    final d = l.copy(newId: id)..name = name;
    final a = l.prop(Props.anchor).valueAt(l.start);
    d.parentId = l.id;
    d.is3D = l.is3D;
    d.path = null;
    d.matte = null;
    d.props.remove(Props.pathProgress);
    d.props[Props.anchor] = AnimProp([a[0], a[1], 0]);
    d.props[Props.position] = AnimProp([a[0] + dx, a[1] + dy, dz]);
    d.props[Props.scale] = AnimProp([100, 100, 100]);
    d.props[Props.rotation] = AnimProp([0, 0, 0]);
    d.props[Props.opacity] = AnimProp([100]);
    d.effects.clear();
    d.masks.clear();
    final t = d.text!;
    t.extrude = 0;
    t.shadow = false;
    t.boxColor = 0;
    t.outline = 0;
    t.stroke = 0;
    t.marks.clear();
    SceneLights.markHelper(d);
    return d;
  }

  static void _extrudeText(Composition comp, Map<String, dynamic> c, CommandResult r) {
    final l = _layer(comp, c['layer'], 'layer');
    final t = l.text;
    if (l.type != LayerType.text || t == null) throw CommandError('extrude_text works on text layers ("${l.id}" is ${l.type.name})');
    final depth = _optNum(c, 'depth');
    if (depth != null) {
      t.extrude = depth.clamp(0.0, 400.0).toDouble();
    } else if (t.extrude <= 0) {
      t.extrude = math.max(6.0, t.fontSize * 0.12).roundToDouble();
    }
    if (c['color'] != null) t.extrudeColor = _argb(_rgb(c['color'], 'color'));
    final notes = <String>['depth ${t.extrude.round()} px'];

    // Bevel: a light copy behind the face, shifted against the edge
    // direction, so only a thin lit rim shows on the top-left edges.
    final bevelId = '${l.id}_bevel', sweepId = '${l.id}_sweep';
    final bv = c['bevel'];
    if (bv != null) {
      comp.layers.removeWhere((o) => o.id == bevelId);
      if (bv != false && bv != 0 && t.extrude > 0) {
        final bm = bv is Map ? bv : const {};
        final amount = (bv is num ? bv.toDouble() : _n(bm, 'amount', 70)).clamp(0.0, 100.0).toDouble();
        final size = _n(bm, 'size', math.max(1.5, t.fontSize * 0.022)).clamp(0.5, 20.0).toDouble();
        final d = _textRider(l, bevelId, '${l.name} bevel', dx: -_edgeX * size, dy: -_edgeY * size, dz: 1);
        d.text!.color = bm['color'] == null ? 0xFFFFFFFF : _argb(_rgb(bm['color'], 'bevel color'));
        d.props[Props.opacity] = AnimProp([amount]);
        comp.layers.insert(comp.indexOf(l.id) + 1, d);
        r.createdIds.add(bevelId);
        notes.add('bevel highlight');
      }
    }

    // Reflection sweep: a bright copy over the face, seen only through a
    // soft band that travels across the letters.
    final sv = c['sweep'];
    if (sv != null) {
      comp.layers.removeWhere((o) => o.id == sweepId);
      if (sv != false) {
        final sm = sv is Map ? sv : const {};
        final start = _optNum(sm, 'start') ?? l.start + 0.4;
        final dur = math.max(comp.frameDuration * 2, _n(sm, 'duration', 1.2));
        final repeat = _n(sm, 'repeat', 0);
        final band = l.width * _n(sm, 'width', 0.18).clamp(0.02, 1.0).toDouble();
        final d = _textRider(l, sweepId, '${l.name} sweep', dz: -1);
        d.text!.color = sm['color'] == null ? 0xFFFFFFFF : _argb(_rgb(sm['color'], 'sweep color'));
        d.blendMode = 'screen';
        d.props[Props.opacity] = AnimProp([_n(sm, 'opacity', 70).clamp(0.0, 100.0).toDouble()]);
        final m = MotionPresets.newMask(d, '${sweepId}_band');
        m.props['size']!.staticValue = [band, l.height * 1.8];
        m.props['feather']!.staticValue = [band * 0.5];
        final center = m.props['center']!;
        final x0 = -band * 1.5, x1 = l.width + band * 1.5, cy = l.height / 2;
        center.staticValue = [x0, cy];
        var n = 0;
        for (var ts = start; ts < l.end - 1e-6 && n < 40; ts += math.max(repeat, dur + 0.2)) {
          center.setKeyframe(ts, [x0, cy], easing: Easing.easyEase);
          center.setKeyframe(ts + dur, [x1, cy], easing: Easing.hold);
          n++;
          if (repeat <= 0) break;
        }
        d.masks.add(m);
        comp.layers.insert(comp.indexOf(l.id), d);
        r.createdIds.add(sweepId);
        notes.add(n > 1 ? '$n reflection sweeps' : 'reflection sweep at ${start.toStringAsFixed(2)} s');
      }
    }
    r.log.add('Extruded ${l.name}: ${notes.join(', ')}');
  }
}
