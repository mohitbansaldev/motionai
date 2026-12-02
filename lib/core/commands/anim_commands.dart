import 'dart:convert';
import 'dart:math' as math;

import '../engine/anim_links.dart';
import '../model/anim_modifiers.dart';
import '../model/anim_prop.dart';
import '../model/ease_presets.dart';
import '../model/easing.dart';
import '../model/layer.dart';
import '../model/marker.dart';
import '../model/project.dart';
import 'edit_commands.dart';

/// v4-anim: After Effects style animation core.
///
///   set_modifier {target, prop, type: wiggle|loop|time|link, ...}
///       wiggle {freq?: 1, amp?: 10 | [x, y, z], seed?: 0, octaves?: 1}
///       loop   {mode?: cycle|pingpong|offset|continue, direction?: out|in|both}
///       time   {rate?: 1, delay?: 0}
///       link   {layer: source layer id | "camera", source_prop?: (same prop), scale?: 1, offset?: 0 | [..], delay?: 0, add?: false}
///              (or nested: link: {layer, prop, scale, offset, delay, add})
///   clear_modifier {target, prop?, type?}
///   apply_ease {layers: [ids] | "all" | target: id | "camera", prop?, preset, from?, to?, include_hold?}
///   stagger_keys {layers: [ids], offset, prop?, reverse?}
///   list_ease_presets {}
///   add_marker {time?, label?, layer?, color?} · remove_marker {time?, label?, layer?, all?} · list_markers {layer?}
///   snap_to_markers {layers: [ids] | "all", tolerance?: 0.25, mode?: start|end|keys, markers?: comp|all}
///   speed_ramp {layer, points: [{t, speed}], ease?, steps?: 6, mute?} · speed_ramp {layer, clear: true, speed?: 1}
///
/// Runs inside the dispatcher: atomic and one undo step.
class AnimCommands {
  static const ops = [
    'set_modifier', 'clear_modifier', 'apply_ease', 'stagger_keys', 'list_ease_presets',
    'add_marker', 'remove_marker', 'list_markers', 'snap_to_markers', 'speed_ramp',
  ];

  static void run(Project p, Map<String, dynamic> c, double now, CommandResult r) {
    final comp = p.editComp;
    switch (c['op']) {
      case 'set_modifier':
        _setModifier(comp, c, r);
      case 'clear_modifier':
        _clearModifier(comp, c, r);
      case 'apply_ease':
        _applyEase(comp, c, r);
      case 'stagger_keys':
        _staggerKeys(comp, c, r);
      case 'list_ease_presets':
        r.log.add(jsonEncode(EasePresets.curves));
      case 'add_marker':
        _addMarker(comp, c, now, r);
      case 'remove_marker':
        _removeMarker(comp, c, r);
      case 'list_markers':
        _listMarkers(comp, c, r);
      case 'snap_to_markers':
        _snapToMarkers(comp, c, r);
      case 'speed_ramp':
        _speedRamp(p, comp, c, r);
    }
  }

  // ------------------------------------------------------------- helpers

  static double? _num(Map<String, dynamic> c, String k) {
    final v = c[k];
    if (v == null) return null;
    if (v is num) return v.toDouble();
    throw CommandError('"$k" must be a number');
  }

  static List<double>? _list(dynamic v, String k) {
    if (v == null) return null;
    if (v is num) return [v.toDouble()];
    if (v is List && v.isNotEmpty && v.every((e) => e is num)) return [for (final e in v) (e as num).toDouble()];
    throw CommandError('"$k" must be a number or a list of numbers');
  }

  static Layer _layer(Composition comp, dynamic id) {
    final l = id is String ? comp.layerById(id) : null;
    if (l == null) {
      throw CommandError('No layer "$id". Layers: ${comp.layers.map((l) => '${l.id} (${l.name})').join(', ')}');
    }
    return l;
  }

  /// "layers": [ids] or "all".
  static List<Layer> _layers(Composition comp, dynamic v, String op) {
    if (v == 'all') return List.of(comp.layers);
    if (v is! List || v.isEmpty) throw CommandError('$op needs "layers": [layer ids] (or "all")');
    return [for (final id in v) _layer(comp, '$id')];
  }

  static int _color(dynamic v) {
    if (v is int) return v;
    if (v is String) {
      var s = v.trim().replaceFirst('#', '').replaceFirst('0x', '');
      if (s.length == 6) s = 'FF$s';
      final n = int.tryParse(s, radix: 16);
      if (n != null && s.length == 8) return n;
    }
    throw CommandError('Bad color ${jsonEncode(v)} (use "#RRGGBB")');
  }

  static String _hex(int argb) => '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  static Easing _ease(dynamic e) {
    if (e is! String && e is! Map) {
      throw CommandError('Missing ease: give "preset" (${EasePresets.names.join(', ')}) or an ease name / bezier');
    }
    try {
      return Easing.fromJson(e is Map ? Map<String, dynamic>.from(e) : e);
    } on FormatException catch (ex) {
      throw CommandError('${ex.message}. Use linear, hold, ease_in, ease_out, easy_ease, bounce, elastic, back, '
          '${EasePresets.names.join(', ')} or {"type":"bezier","x1":..,"y1":..,"x2":..,"y2":..}');
    }
  }

  /// "position.y" → (position, 1).
  static ({String key, int? component}) _splitProp(dynamic raw) {
    if (raw is! String || raw.isEmpty) throw CommandError('Missing "prop"');
    final dot = raw.indexOf('.');
    if (dot <= 0) return (key: raw, component: null);
    final component = const {'x': 0, 'y': 1, 'z': 2}[raw.substring(dot + 1)];
    if (component == null) throw CommandError('Bad component in "$raw" (use .x, .y or .z)');
    return (key: raw.substring(0, dot), component: component);
  }

  /// The property map a command addresses: camera, a layer, one of its effects or masks.
  static Map<String, AnimProp> _propMap(Composition comp, Map<String, dynamic> c, {bool layerAlias = true}) {
    final target = c['target'] ?? (layerAlias ? c['layer'] : null);
    if (target == null) throw CommandError('Missing "target" (a layer id or "camera")');
    if (target == 'camera') return comp.camera.props;
    final l = _layer(comp, target);
    if (c['effect'] != null) {
      final e = c['effect'] is String ? l.effectById(c['effect'] as String) : null;
      if (e == null) {
        throw CommandError('No effect "${c['effect']}" on "${l.id}". Effects: ${l.effects.map((e) => '${e.id} (${e.type})').join(', ')}');
      }
      return e.params;
    }
    if (c['mask'] != null) {
      final m = c['mask'] is String ? l.maskById(c['mask'] as String) : null;
      if (m == null) throw CommandError('No mask "${c['mask']}" on "${l.id}". Masks: ${l.masks.map((m) => m.id).join(', ')}');
      return m.props;
    }
    return l.props;
  }

  /// Every animatable property of a layer (transform, effects, masks).
  static List<AnimProp> _allProps(Layer l) => [
        ...l.props.values,
        for (final e in l.effects) ...e.params.values,
        for (final m in l.masks) ...m.props.values,
      ];

  // ----------------------------------------------------------- modifiers

  static void _setModifier(Composition comp, Map<String, dynamic> c, CommandResult r) {
    final type = '${c['type'] ?? ''}';
    if (!PropModifier.types.contains(type)) {
      throw CommandError('set_modifier needs "type": ${PropModifier.types.join(' | ')}');
    }
    // For a link, "layer" names the SOURCE, so the destination must be "target".
    final props = _propMap(comp, c, layerAlias: type != 'link');
    final sp = _splitProp(c['prop']);
    final p = props[sp.key];
    if (p == null) throw CommandError('No property "${sp.key}" on ${c['target'] ?? c['layer']}. Properties: ${props.keys.join(', ')}');
    final pc = sp.component;
    if (pc != null && pc >= p.dims) throw CommandError('"${sp.key}" has only ${p.dims} dimension(s)');
    final cur = p.modifier(type);

    switch (type) {
      case 'wiggle':
        final double freq = _num(c, 'freq') ?? cur?.freq ?? 1.0;
        if (freq <= 0 || freq > 60) throw CommandError('wiggle "freq" must be between 0 and 60 (changes per second)');
        var amp = _list(c['amp'], 'amp') ?? cur?.amp ?? [10.0];
        if (pc != null) {
          // "position.y": only that dimension moves.
          final a = pc < amp.length ? amp[pc] : amp.last;
          amp = [for (int i = 0; i < p.dims; i++) i == pc ? a : 0.0];
        }
        final seed = (_num(c, 'seed') ?? cur?.seed.toDouble() ?? 0.0).round();
        final oct = (_num(c, 'octaves') ?? cur?.octaves.toDouble() ?? 1.0).round().clamp(1, 6).toInt();
        p.setModifier(PropModifier('wiggle', freq: freq, amp: amp, seed: seed, octaves: oct));
        r.log.add('wiggle on ${sp.key}: $freq/s, ±${amp.map((a) => a.toStringAsFixed(1)).join('/')}');
      case 'loop':
        final mode = '${c['mode'] ?? cur?.mode ?? 'cycle'}'.replaceAll('_', '').replaceAll('-', '').toLowerCase();
        if (!PropModifier.loopModes.contains(mode)) {
          throw CommandError('loop "mode" must be ${PropModifier.loopModes.join(' | ')}');
        }
        final dir = '${c['direction'] ?? cur?.direction ?? 'out'}';
        if (!PropModifier.loopDirections.contains(dir)) {
          throw CommandError('loop "direction" must be ${PropModifier.loopDirections.join(' | ')}');
        }
        p.setModifier(PropModifier('loop', mode: mode, direction: dir));
        if (p.keyframes.length < 2) r.log.add('loop on ${sp.key}: no effect until the property has 2 or more keyframes');
      case 'time':
        final double rate = _num(c, 'rate') ?? cur?.rate ?? 1.0;
        if (rate.abs() > 16) throw CommandError('time "rate" must be between -16 and 16');
        p.setModifier(PropModifier('time', rate: rate, delay: _num(c, 'delay') ?? cur?.delay ?? 0.0));
      case 'link':
        final nested = c['link'] is Map;
        final s = nested ? Map<String, dynamic>.from(c['link'] as Map) : c;
        final srcLayer = s['layer'];
        if (srcLayer is! String) throw CommandError('link needs "layer": the layer to follow (or "camera")');
        final srcProps = AnimLinks.propsOf(comp, srcLayer);
        if (srcProps == null) {
          _layer(comp, srcLayer); // throws with the list of layers
          throw CommandError('No layer "$srcLayer"');
        }
        final rawSrc = (nested ? s['prop'] : s['source_prop']) ?? sp.key;
        final ss = _splitProp(rawSrc);
        final src = srcProps[ss.key];
        if (src == null) throw CommandError('No property "${ss.key}" on $srcLayer. Properties: ${srcProps.keys.join(', ')}');
        final sc = ss.component;
        if (sc != null && sc >= src.dims) throw CommandError('"${ss.key}" has only ${src.dims} dimension(s)');
        if (identical(src, p)) throw CommandError('A property cannot link to itself');
        if (AnimLinks.wouldCycle(comp, p, src)) {
          throw CommandError('Linking ${sp.key} to $srcLayer.${ss.key} would create a loop of links');
        }
        p.setModifier(PropModifier(
          'link',
          linkLayer: srcLayer,
          linkProp: ss.key,
          linkComponent: sc ?? -1,
          scale: _num(s, 'scale') ?? 1.0,
          offset: _list(s['offset'], 'offset') ?? [0.0],
          delay: _num(s, 'delay') ?? 0.0,
          add: s['add'] == true,
        ));
        AnimLinks.bind(comp);
        r.log.add('${sp.key} follows $srcLayer.${ss.key}');
    }
  }

  static void _clearModifier(Composition comp, Map<String, dynamic> c, CommandResult r) {
    final type = c['type'] == null ? null : '${c['type']}';
    if (type != null && !PropModifier.types.contains(type)) {
      throw CommandError('clear_modifier "type" must be ${PropModifier.types.join(' | ')}');
    }
    final props = _propMap(comp, c);
    final List<AnimProp> list;
    if (c['prop'] != null) {
      final sp = _splitProp(c['prop']);
      final p = props[sp.key];
      if (p == null) throw CommandError('No property "${sp.key}". Properties: ${props.keys.join(', ')}');
      list = [p];
    } else {
      final target = c['target'] ?? c['layer'];
      // No prop: everything on the target (a layer's effects and masks too).
      list = target != 'camera' && c['effect'] == null && c['mask'] == null ? _allProps(_layer(comp, target)) : props.values.toList();
    }
    var n = 0;
    for (final p in list) {
      n += p.clearModifiers(type);
    }
    r.log.add('Removed $n modifier(s)');
  }

  // ---------------------------------------------------- eases and overlap

  static void _applyEase(Composition comp, Map<String, dynamic> c, CommandResult r) {
    final ease = _ease(c['preset'] ?? c['ease']);
    final from = _num(c, 'from') ?? double.negativeInfinity;
    final to = _num(c, 'to') ?? double.infinity;
    final key = c['prop'] == null ? null : _splitProp(c['prop']).key;
    final includeHold = c['include_hold'] == true;

    final sets = <List<AnimProp>>[];
    if (c['layers'] != null) {
      for (final l in _layers(comp, c['layers'], 'apply_ease')) {
        sets.add(key == null ? _allProps(l) : [if (l.props[key] != null) l.props[key]!]);
      }
    } else {
      final target = c['target'] ?? c['layer'];
      if (target == null) throw CommandError('apply_ease needs "layers": [ids] or "target": a layer id | "camera"');
      final props = _propMap(comp, c);
      if (key != null) {
        if (props[key] == null) throw CommandError('No property "$key" on $target. Properties: ${props.keys.join(', ')}');
        sets.add([props[key]!]);
      } else if (target == 'camera' || c['effect'] != null || c['mask'] != null) {
        sets.add(props.values.toList());
      } else {
        sets.add(_allProps(_layer(comp, target)));
      }
    }
    var n = 0;
    for (final set in sets) {
      for (final p in set) {
        for (final k in p.keyframes) {
          if (k.time < from - kTimeEpsilon || k.time > to + kTimeEpsilon) continue;
          if (k.easing.type == EaseType.hold && !includeHold) continue; // a hold is a cut, not a curve
          k.easing = ease;
          n++;
        }
      }
    }
    if (n == 0) throw CommandError('apply_ease found no keyframes to restyle (check "prop", "from", "to")');
    r.log.add('Restyled $n keyframe(s)');
  }

  static void _staggerKeys(Composition comp, Map<String, dynamic> c, CommandResult r) {
    final layers = _layers(comp, c['layers'], 'stagger_keys');
    final offset = _num(c, 'offset');
    if (offset == null) throw CommandError('stagger_keys needs "offset" (seconds between one layer and the next)');
    final key = c['prop'] == null ? null : _splitProp(c['prop']).key;
    final order = c['reverse'] == true ? layers.reversed.toList() : layers;
    var n = 0;
    for (int i = 0; i < order.length; i++) {
      final dt = offset * i;
      if (dt == 0) continue;
      final l = order[i];
      final props = key == null ? _allProps(l) : [if (l.props[key] != null) l.props[key]!];
      for (final p in props) {
        if (p.keyframes.isEmpty) continue;
        p.shift(dt);
        n += p.keyframes.length;
      }
    }
    r.log.add('Staggered $n keyframe(s) over ${order.length} layer(s), ${offset}s apart');
  }

  // -------------------------------------------------------------- markers

  static void _sortMarkers(Composition comp) {
    // Drop markers of layers that no longer exist, then order by time.
    comp.markers.removeWhere((m) => m.layerId != null && comp.layerById(m.layerId!) == null);
    comp.markers.sort((a, b) => a.time.compareTo(b.time));
  }

  static void _addMarker(Composition comp, Map<String, dynamic> c, double now, CommandResult r) {
    final t = _num(c, 'time') ?? now;
    if (t < 0) throw CommandError('Marker "time" must be 0 or more');
    final String? layerId = c['layer'] == null ? null : _layer(comp, c['layer']).id;
    final label = c['label'] == null ? '' : '${c['label']}';
    Marker? hit;
    for (final m in comp.markers) {
      if (m.layerId == layerId && (m.time - t).abs() < kTimeEpsilon) hit = m;
    }
    if (hit != null) {
      if (c['label'] != null) hit.label = label;
      if (c['color'] != null) hit.color = _color(c['color']);
    } else {
      comp.markers.add(Marker(
        time: t,
        label: label,
        color: c['color'] == null ? Marker.defaultColor : _color(c['color']),
        layerId: layerId,
      ));
    }
    _sortMarkers(comp);
    r.log.add('Marker${label.isEmpty ? '' : ' "$label"'} at ${t.toStringAsFixed(2)}s${layerId == null ? '' : ' on $layerId'}');
  }

  static void _removeMarker(Composition comp, Map<String, dynamic> c, CommandResult r) {
    final t = _num(c, 'time');
    final label = c['label'] == null ? null : '${c['label']}';
    final String? layerId = c['layer'] == null ? null : '${c['layer']}';
    final all = c['all'] == true;
    if (!all && t == null && label == null) {
      throw CommandError('remove_marker needs "time", "label" or "all": true');
    }
    final tol = math.max(kTimeEpsilon, comp.frameDuration / 2);
    final before = comp.markers.length;
    comp.markers.removeWhere((m) {
      if (c['layer'] != null && m.layerId != layerId) return false;
      if (all) return true;
      if (c['layer'] == null && t != null && label == null && m.layerId != null) return false; // a bare time means the comp marker
      if (t != null && (m.time - t).abs() > tol) return false;
      if (label != null && m.label != label) return false;
      return true;
    });
    final n = before - comp.markers.length;
    if (n == 0 && !all) {
      throw CommandError('No such marker. Markers: ${comp.markers.map((m) => '${m.time.toStringAsFixed(2)}s "${m.label}"${m.layerId == null ? '' : ' (${m.layerId})'}').join(', ')}');
    }
    _sortMarkers(comp);
    r.log.add('Removed $n marker(s)');
  }

  static void _listMarkers(Composition comp, Map<String, dynamic> c, CommandResult r) {
    _sortMarkers(comp);
    final String? layerId = c['layer'] == null ? null : '${c['layer']}';
    r.log.add(jsonEncode([
      for (final m in comp.markers)
        if (layerId == null || m.layerId == layerId)
          {'time': m.time, 'label': m.label, 'color': _hex(m.color), if (m.layerId != null) 'layer': m.layerId},
    ]));
  }

  static void _snapToMarkers(Composition comp, Map<String, dynamic> c, CommandResult r) {
    final layers = _layers(comp, c['layers'], 'snap_to_markers');
    final tol = _num(c, 'tolerance') ?? 0.25;
    if (tol <= 0) throw CommandError('"tolerance" must be more than 0 (seconds)');
    final mode = '${c['mode'] ?? 'start'}';
    if (mode != 'start' && mode != 'end' && mode != 'keys') throw CommandError('snap_to_markers "mode" must be start | end | keys');
    _sortMarkers(comp);
    final allMarkers = c['markers'] == 'all';
    final times = [
      for (final m in comp.markers)
        if (allMarkers || m.layerId == null) m.time,
    ];
    if (times.isEmpty) throw CommandError('No ${allMarkers ? '' : 'comp '}markers to snap to. Use add_marker first');

    double? nearest(double t) {
      double? best;
      for (final m in times) {
        final d = (m - t).abs();
        if (d <= tol && (best == null || d < (best - t).abs())) best = m;
      }
      return best;
    }

    var n = 0;
    for (final l in layers) {
      if (mode == 'keys') {
        for (final p in _allProps(l)) {
          var changed = false;
          for (final k in p.keyframes) {
            final m = nearest(k.time);
            if (m != null && (m - k.time).abs() > 1e-9) {
              k.time = m;
              changed = true;
              n++;
            }
          }
          if (!changed) continue;
          p.keyframes.sort((a, b) => a.time.compareTo(b.time));
          // Two keys that landed on the same marker: the first one stays.
          for (int i = p.keyframes.length - 1; i > 0; i--) {
            if ((p.keyframes[i].time - p.keyframes[i - 1].time).abs() < kTimeEpsilon) p.keyframes.removeAt(i);
          }
        }
        continue;
      }
      final edge = mode == 'end' ? l.end : l.start;
      final m = nearest(edge);
      if (m == null || (m - edge).abs() < 1e-9) continue;
      final newStart = mode == 'end' ? m - l.duration : m;
      if (newStart < 0) continue;
      final dt = newStart - l.start;
      l.moveTo(newStart);
      for (final mk in comp.markers) {
        if (mk.layerId == l.id) mk.time += dt; // the layer's own markers travel with it
      }
      if (l.end > comp.duration) comp.duration = l.end;
      n++;
    }
    _sortMarkers(comp);
    r.log.add(mode == 'keys' ? 'Snapped $n keyframe(s) to markers' : 'Snapped $n layer(s) to markers');
  }

  // ----------------------------------------------------------- speed ramp

  /// A ramp is built from the existing constant-speed model: the layer is cut
  /// into short pieces, each with its own `speed` and a `sourceIn` that
  /// carries on where the piece before stopped. Preview, export and audio
  /// need no change. Pieces after the first are `<layer>_r1`, `<layer>_r2`, …
  static void _speedRamp(Project project, Composition comp, Map<String, dynamic> c, CommandResult r) {
    final l = _layer(comp, c['layer']);
    if (l.type != LayerType.video && l.type != LayerType.comp) {
      throw CommandError('speed_ramp works on video and comp layers ("${l.id}" is ${l.type.name})');
    }

    // Put the pieces of an earlier ramp back together first.
    final prefix = '${l.id}_r';
    final old = [
      for (final o in comp.layers)
        if (o.id.startsWith(prefix) && int.tryParse(o.id.substring(prefix.length)) != null) o,
    ];
    var end = l.end;
    for (final o in old) {
      if (o.end > end) end = o.end;
      comp.layers.remove(o);
      for (final other in comp.layers) {
        if (other.parentId == o.id) other.parentId = l.id;
        if (other.matte?.layerId == o.id) other.matte = null;
      }
      comp.markers.removeWhere((m) => m.layerId == o.id);
    }
    l.duration = end - l.start;

    final raw = c['points'];
    if (c['clear'] == true || raw == null || (raw is List && raw.isEmpty)) {
      final double s = _num(c, 'speed') ?? 1.0;
      if (s <= 0 || s > 16) throw CommandError('speed must be between 0 and 16');
      l.speed = s;
      r.log.add('speed_ramp cleared on ${l.id}: one piece at ${s}x');
      return;
    }
    if (raw is! List) throw CommandError('speed_ramp needs "points": [{t, speed}, ...] (t = composition seconds)');

    final pts = <List<double>>[];
    for (final e in raw) {
      double? t, s;
      if (e is Map) {
        final tv = e['t'] ?? e['time'];
        final sv = e['speed'];
        if (tv is num) t = tv.toDouble();
        if (sv is num) s = sv.toDouble();
      } else if (e is List && e.length >= 2 && e[0] is num && e[1] is num) {
        t = (e[0] as num).toDouble();
        s = (e[1] as num).toDouble();
      }
      if (t == null || s == null) throw CommandError('Each speed_ramp point is {t: seconds, speed: number}');
      if (s <= 0 || s > 16) throw CommandError('Point speed must be more than 0 and at most 16 (a freeze is not possible; use 0.05)');
      pts.add([t, s]);
    }
    pts.sort((a, b) => a[0].compareTo(b[0]));
    final ease = c['ease'] == null ? Easing.easyEase : _ease(c['ease']);
    final steps = (_num(c, 'steps') ?? 6.0).round().clamp(1, 24).toInt();
    final frame = comp.frameDuration;
    final s0 = l.start, e0 = l.end;

    double speedAt(double t) {
      if (t <= pts.first[0]) return pts.first[1];
      if (t >= pts.last[0]) return pts.last[1];
      for (int i = 0; i + 1 < pts.length; i++) {
        final a = pts[i], b = pts[i + 1];
        if (t > b[0]) continue;
        final span = b[0] - a[0];
        final k = span <= 0 ? 1.0 : ease.transform((t - a[0]) / span);
        return (a[1] + (b[1] - a[1]) * k).clamp(0.05, 16.0).toDouble();
      }
      return pts.last[1];
    }

    // Cut times: every point, plus `steps` pieces inside each change of speed.
    final cuts = <double>[];
    for (final p in pts) {
      cuts.add(p[0]);
    }
    for (int i = 0; i + 1 < pts.length; i++) {
      final a = pts[i], b = pts[i + 1];
      final span = b[0] - a[0];
      if (span <= 0 || (a[1] - b[1]).abs() < 1e-6) continue;
      final n = math.min(steps, math.max(1, (span / frame).floor()));
      for (int k = 1; k < n; k++) {
        cuts.add(a[0] + span * k / n);
      }
    }
    final bounds = <double>[s0];
    final snapped = [for (final t in cuts) comp.snapToFrame(t)]..sort();
    for (final t in snapped) {
      if (t <= bounds.last + frame / 2 || t >= e0 - frame / 2) continue;
      bounds.add(t);
    }
    bounds.add(e0);
    // One speed per piece (taken at its middle); neighbours at the same speed are one piece.
    final segs = <List<double>>[]; // [from, to, speed]
    for (int i = 0; i + 1 < bounds.length; i++) {
      final a = bounds[i], b = bounds[i + 1];
      final sp = speedAt((a + b) / 2);
      if (segs.isNotEmpty && (segs.last[2] - sp).abs() < 1e-9) {
        segs.last[1] = b;
      } else {
        segs.add([a, b, sp]);
      }
    }
    final count = segs.length;
    if (count > 64) throw CommandError('speed_ramp would cut "${l.id}" into $count pieces (max 64): use fewer points or steps');

    final baseName = l.name;
    final index = comp.indexOf(l.id);
    var src = l.sourceIn;
    final pieces = <Layer>[];
    final speeds = <double>[];
    for (int i = 0; i < count; i++) {
      final a = segs[i][0], b = segs[i][1], sp = segs[i][2];
      final Layer piece;
      if (i == 0) {
        piece = l;
      } else {
        final id = '$prefix$i';
        if (comp.layerById(id) != null) throw CommandError('Layer id "$id" already exists');
        piece = l.copy(newId: id)..name = '$baseName (ramp ${i + 1})';
        piece.start = a; // keyframes stay where they are in comp time
        r.createdIds.add(id);
      }
      piece.duration = b - a;
      piece.speed = sp;
      piece.sourceIn = src;
      src += (b - a) * sp;
      pieces.add(piece);
      speeds.add(sp);
    }
    // Later pieces go just above the layer, like split_layer.
    for (int i = 1; i < pieces.length; i++) {
      comp.layers.insert(index, pieces[i]);
    }
    if (c['mute'] == true) {
      for (final piece in pieces) {
        final v = piece.prop(Props.volume);
        v.keyframes.clear();
        v.staticValue = [0];
      }
    }

    r.log.add('speed_ramp on ${l.id}: $count piece(s), ${speeds.map((s) => s.toStringAsFixed(2)).join(' → ')}x');
    // Does the source have enough material?
    double? have;
    if (l.type == LayerType.video) {
      final m = l.mediaId == null ? null : project.media[l.mediaId!];
      if (m != null && m.duration > 0) have = m.duration;
    } else if (!l.loop && l.compId != null) {
      have = project.compById(l.compId!)?.duration;
    }
    if (have != null && src > have + 1e-3) {
      r.log.add('speed_ramp: needs ${src.toStringAsFixed(2)}s of source but it is ${have.toStringAsFixed(2)}s long: '
          '${l.type == LayerType.video ? 'the last frame holds' : 'the layer goes empty'} at the end (trim the layer or lower the speeds)');
    }
    if (project.seqShots.containsKey(l.id)) {
      r.log.add('speed_ramp: "${l.id}" is a shot; update_shot / sequence rebuild it as one piece (run speed_ramp again after them)');
    }
  }
}
