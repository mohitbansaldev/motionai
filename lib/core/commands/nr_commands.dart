import 'dart:math' as math;

import '../model/camera.dart';
import '../model/layer.dart';
import '../model/project.dart';
import 'edit_commands.dart';

/// win-46 — Mohitflix NR scene builders. Each op expands into ordinary edit
/// commands (one undo step), so everything stays editable afterwards.
///
///  light_pool      motivated light: lamp / TV / siren glow with falloff + flicker
///  page_drop       a page / photo / card falls onto a surface in 3D and lands
///  page_turn       a page curls and slides off the stack (never goes edge-on)
///  highlight_box   marker / underline / glow_frame / censor on a box of a layer
///  frame_on        3D camera moves so a box of a 3D layer fills the frame
///  wall_project    glowing projected text on a wall, typed, flickering, glitch cue
///  glow_crack      glowing cracks that branch out from a point on a cue word
///  screen_popout   content plays in a screen, holds, then flies out to full frame
///  object_wipe     an object passes the lens and swaps the scene behind it
class NrCommands {
  static const ops = [
    'light_pool', 'page_drop', 'page_turn', 'highlight_box', 'frame_on',
    'wall_project', 'glow_crack', 'screen_popout', 'object_wipe',
    'report_page', 'nr_name_tag', 'mood_look', 'atmosphere_pack', 'map_flows',
  ];

  static void run(Project p, Map<String, dynamic> c, double now, CommandResult r,
      void Function(Map<String, dynamic>) exec) {
    final out = <Map<String, dynamic>>[];
    switch (c['op']) {
      case 'light_pool':
        _lightPool(c, out);
        break;
      case 'page_drop':
        _pageDrop(p, c, out);
        break;
      case 'page_turn':
        _pageTurn(p, c, out);
        break;
      case 'highlight_box':
        _highlight(p, c, out);
        break;
      case 'frame_on':
        _frameOn(p, c, now, out);
        break;
      case 'wall_project':
        _wallProject(c, out);
        break;
      case 'glow_crack':
        _glowCrack(c, out);
        break;
      case 'screen_popout':
        _popout(p, c, now, out);
        break;
      case 'object_wipe':
        _objectWipe(p, c, out);
        break;
      case 'report_page':
        _reportPage(c, out);
        break;
      case 'nr_name_tag':
        _nameTag(c, out);
        break;
      case 'mood_look':
        _mood(p, c, out);
        break;
      case 'atmosphere_pack':
        _atmos(p, c, out);
        break;
      case 'map_flows':
        _mapFlows(c, out);
        break;
    }
    for (final cmd in out) {
      exec(cmd);
    }
    r.log.add('${c['op']}: ${out.length} steps');
  }

  // ------------------------------------------------------------ helpers
  static double _n(Map c, String k, double d) {
    final v = c[k];
    if (v == null) return d;
    if (v is num) return v.toDouble();
    throw CommandError('"$k" must be a number');
  }

  static List<double> _v(Map c, String k, List<double> d) {
    final v = c[k];
    if (v == null) return d;
    if (v is List) return v.map((e) => (e as num).toDouble()).toList();
    throw CommandError('"$k" must be a list of numbers');
  }

  static String _s(Map c, String k, String d) => (c[k] as String?) ?? d;

  static Layer _layer(Project p, dynamic id) {
    if (id is! String) throw CommandError('Missing "layer"');
    final l = p.editComp.layerById(id);
    if (l == null) throw CommandError('No layer "$id"');
    return l;
  }

  static Map<String, dynamic> _k(String t, String prop, double time, List<double> v, [String? ease]) => {
        'op': 'set_keyframe', 'target': t, 'prop': prop, 'time': time, 'value': v,
        if (ease != null) 'ease': ease,
      };

  static String _id(Map c, String base) => (c['id'] as String?) ?? '${base}_${DateTime.now().microsecondsSinceEpoch % 100000}';

  // ------------------------------------------------------------ light_pool
  static void _lightPool(Map<String, dynamic> c, List<Map<String, dynamic>> o) {
    final id = _id(c, 'light');
    final start = _n(c, 'start', 0), dur = _n(c, 'duration', 5);
    final amt = _n(c, 'amount', 35);
    final size = _v(c, 'size', [1400, 1000]);
    o.add({
      'op': 'add_layer', 'type': 'shape', 'id': id, 'kind': 'ellipse', 'width': size[0], 'height': size[1],
      'fill': _s(c, 'color', '#FFB866'), 'position': _v(c, 'position', [300, 200]),
      'start': start, 'duration': dur, if (c['parent'] != null) 'parent': c['parent'],
    });
    o.add({'op': 'update_layer', 'layer': id, 'blend': 'screen'});
    o.add({'op': 'add_effect', 'layer': id, 'effect': 'blur', 'params': {'amount': _n(c, 'softness', 170)}});
    o.add(_k(id, 'opacity', start, [amt], 'hold'));
    // flicker: list of times where the light stutters
    for (final f in (c['flicker'] as List? ?? const [])) {
      final t = (f as num).toDouble();
      o
        ..add(_k(id, 'opacity', t, [amt * .2], 'hold'))
        ..add(_k(id, 'opacity', t + .07, [amt * .9], 'hold'))
        ..add(_k(id, 'opacity', t + .14, [amt * .3], 'hold'))
        ..add(_k(id, 'opacity', t + .26, [amt], 'hold'));
    }
    // pulse: siren-style breathing
    final pulse = c['pulse'];
    if (pulse is num && pulse > 0) {
      for (double t = start; t < start + dur; t += pulse.toDouble()) {
        o.add(_k(id, 'opacity', t, [amt]));
        o.add(_k(id, 'opacity', t + pulse.toDouble() / 2, [amt * .25]));
      }
    }
  }

  // ------------------------------------------------------------ page_drop / page_turn
  static void _pageDrop(Project p, Map<String, dynamic> c, List<Map<String, dynamic>> o) {
    final l = _layer(p, c['layer']);
    final at = _n(c, 'at', l.start), d = _n(c, 'duration', .8);
    final pos = l.props['position']!.valueAt(at);
    final rot = _n(c, 'rotation', 0);
    final from = _v(c, 'from', [pos[0], -500, (pos.length > 2 ? pos[2] : 0) - 350]);
    o
      ..add({'op': 'update_layer', 'layer': l.id, 'is3d': true})
      ..add(_k(l.id, 'position', at, from, 'ease_out'))
      ..add(_k(l.id, 'position', at + d, pos))
      ..add(_k(l.id, 'rotation', at, [70, rot * 4 - 10, rot + 10], 'ease_out'))
      ..add(_k(l.id, 'rotation', at + d, [0, 0, rot]))
      ..add(_k(l.id, 'opacity', at, [0]))
      ..add(_k(l.id, 'opacity', at + .15, [100]))
      ..add({'op': 'add_effect', 'layer': l.id, 'effect': 'shadow', 'params': {'distance': 22, 'angle': 120, 'blur': 40, 'opacity': 80}})
      ..add({'op': 'add_sfx', 'kind': 'paper', 'time': at + d * .8});
  }

  static void _pageTurn(Project p, Map<String, dynamic> c, List<Map<String, dynamic>> o) {
    final l = _layer(p, c['layer']);
    final at = _n(c, 'at', l.start), d = _n(c, 'duration', .7);
    final pos = l.props['position']!.valueAt(at);
    final dir = _s(c, 'direction', 'left') == 'right' ? 1.0 : -1.0;
    final curl = '${l.id}_turn';
    o
      ..add({'op': 'update_layer', 'layer': l.id, 'is3d': true})
      ..add({'op': 'add_effect', 'layer': l.id, 'effect': 'page_curl', 'id': curl,
        'params': {'progress': 0, 'angle': dir < 0 ? 200 : 340, 'shadow': 70}})
      ..add({'op': 'set_effect_param', 'layer': l.id, 'effect': curl, 'param': 'progress', 'value': 0, 'time': at})
      ..add({'op': 'set_effect_param', 'layer': l.id, 'effect': curl, 'param': 'progress', 'value': 55, 'time': at + d * .5})
      ..add({'op': 'set_effect_param', 'layer': l.id, 'effect': curl, 'param': 'progress', 'value': 70, 'time': at + d})
      ..add(_k(l.id, 'position', at, pos, 'ease_in_out'))
      ..add(_k(l.id, 'position', at + d, [pos[0] + dir * 1800, pos[1] - 180, (pos.length > 2 ? pos[2] : 0) - 260]))
      ..add(_k(l.id, 'rotation', at, [0, 0, 0], 'ease_in_out'))
      ..add(_k(l.id, 'rotation', at + d, [-15, 0, dir * 22]))
      ..add({'op': 'trim_layer', 'layer': l.id, 'out': at + d + .05})
      ..add({'op': 'add_sfx', 'kind': 'paper', 'time': at});
  }

  // ------------------------------------------------------------ highlight_box
  /// box = [x0, y0, x1, y1] in the target layer's own pixels.
  static void _highlight(Project p, Map<String, dynamic> c, List<Map<String, dynamic>> o) {
    final l = _layer(p, c['layer']);
    final b = _v(c, 'box', []);
    if (b.length != 4) throw CommandError('highlight_box needs "box": [x0, y0, x1, y1] in the layer\'s pixels');
    final at = _n(c, 'at', l.start), end = _n(c, 'until', l.start + l.duration);
    final style = _s(c, 'style', 'marker');
    final w = b[2] - b[0], h = b[3] - b[1];
    final id = _id(c, 'hl');
    final base = {
      'op': 'add_layer', 'type': 'shape', 'id': id, 'kind': 'rect', 'parent': l.id,
      'is3d': l.is3D, 'start': at, 'duration': end - at,
    };
    switch (style) {
      case 'underline':
        o.add({...base, 'kind': 'line', 'points': [[b[0], b[3] + 4], [b[2], b[3] + 4]],
          'stroke': _s(c, 'color', '#C9302C'), 'stroke_width': _n(c, 'width', 6)});
        o..add(_k(id, 'trim', at, [0, 0], 'ease_out'))..add(_k(id, 'trim', at + .45, [0, 100]));
        o.add({'op': 'add_sfx', 'kind': 'marker', 'time': at});
        return;
      case 'glow_frame':
        o.add({...base, 'width': w + 24, 'height': h + 24, 'position': [b[0] + w / 2, b[1] + h / 2],
          'fill': 'none', 'stroke': _s(c, 'color', '#FFE14A'), 'stroke_width': _n(c, 'width', 8)});
        o.add({'op': 'add_effect', 'layer': id, 'effect': 'deep_glow', 'params': {'amount': 80, 'radius': 30, 'threshold': 5}});
        o..add(_k(id, 'trim', at, [0, 0], 'ease_out'))..add(_k(id, 'trim', at + .6, [0, 100]));
        // light sweep across the box
        final sw = '${id}_sw';
        o
          ..add({...base, 'id': sw, 'width': w * .25, 'height': h * 1.4, 'fill': '#FFFFFF', 'position': [b[0], b[1] + h / 2], 'start': at + .4, 'duration': .7})
          ..add({'op': 'update_layer', 'layer': sw, 'blend': 'overlay'})
          ..add({'op': 'add_effect', 'layer': sw, 'effect': 'blur', 'params': {'amount': 40}})
          ..add(_k(sw, 'rotation', at, [0, 0, 20], 'hold'))
          ..add(_k(sw, 'position', at + .4, [b[0], b[1] + h / 2]))
          ..add(_k(sw, 'position', at + 1.1, [b[2], b[1] + h / 2]))
          ..add({'op': 'add_sfx', 'kind': 'shutter', 'time': at});
        return;
      case 'censor':
        o.add({...base, 'width': w, 'height': h, 'position': [b[0], b[1] + h / 2], 'fill': '#0A0A0A'});
        break;
      default: // marker
        o.add({...base, 'width': w + 10, 'height': h + 6, 'position': [b[0] - 5, b[1] + h / 2], 'fill': _s(c, 'color', '#FFE14A')});
        o.add({'op': 'update_layer', 'layer': id, 'blend': 'multiply'});
    }
    o
      ..add(_k(id, 'anchor', at, [0, (h + 6) / 2, 0], 'hold'))
      ..add(_k(id, 'scale', at, [0, 100], 'ease_out'))
      ..add(_k(id, 'scale', at + _n(c, 'speed', .45), [100, 100]))
      ..add({'op': 'add_sfx', 'kind': 'marker', 'time': at});
  }

  // ------------------------------------------------------------ frame_on
  /// Camera moves so [box] (layer pixels) of a 3D layer fills [fill] of the frame width.
  static void _frameOn(Project p, Map<String, dynamic> c, double now, List<Map<String, dynamic>> o) {
    final l = _layer(p, c['layer']);
    final comp = p.editComp;
    final at = _n(c, 'at', now), hold = _n(c, 'hold', 1.5), travel = _n(c, 'travel', .8);
    final b = _v(c, 'box', [0, 0, l.width, l.height]);
    final fill = _n(c, 'fill', .7);
    // world position of the box centre (layer + one parent level, no rotation)
    List<double> world(Layer x, List<double> pt, double t) {
      final pos = x.props['position']!.valueAt(t);
      final an = x.props['anchor']!.valueAt(t);
      final sc = x.props['scale']!.valueAt(t)[0] / 100;
      final wx = pos[0] + (pt[0] - an[0]) * sc, wy = pos[1] + (pt[1] - an[1]) * sc;
      final wz = pos.length > 2 ? pos[2] : 0.0;
      final s = sc;
      final par = x.parentId == null ? null : comp.layerById(x.parentId!);
      if (par != null) {
        final w = world(par, [wx, wy], t);
        final ps = par.props['scale']!.valueAt(t)[0] / 100;
        return [w[0], w[1], w[2] + wz, s * ps];
      }
      return [wx, wy, wz, s];
    }

    final ctr = world(l, [(b[0] + b[2]) / 2, (b[1] + b[3]) / 2], at + travel);
    final widthWorld = (b[2] - b[0]) * ctr[3];
    final zoom = comp.camera.props[CamProps.zoom]?.valueAt(at)[0] ?? zoomForLens(comp.width, 50);
    final dist = zoom * widthWorld / (comp.width * fill);
    final drift = _n(c, 'drift', .06);
    o
      ..add({'op': 'set_camera_mode', 'mode': '3d'})
      ..add(_k('camera', 'position', at + travel, [ctr[0], ctr[1], ctr[2] - dist], 'ease_in_out'))
      ..add(_k('camera', 'poi', at + travel, [ctr[0], ctr[1], ctr[2]], 'ease_in_out'))
      ..add(_k('camera', 'position', at + travel + hold, [ctr[0] + widthWorld * drift * .3, ctr[1], ctr[2] - dist * (1 - drift)]))
      ..add(_k('camera', 'poi', at + travel + hold, [ctr[0] + widthWorld * drift * .3, ctr[1], ctr[2]]));
  }

  // ------------------------------------------------------------ wall_project
  static void _wallProject(Map<String, dynamic> c, List<Map<String, dynamic>> o) {
    final id = _id(c, 'proj');
    final at = _n(c, 'at', 0), dur = _n(c, 'duration', 4);
    final col = _s(c, 'color', '#9FF3FF');
    o
      ..add({
        'op': 'add_layer', 'type': 'text', 'id': id, 'text': _s(c, 'text', 'UNAUTHORIZED'),
        'font': _s(c, 'font', 'Oswald'), 'font_size': _n(c, 'size', 150), 'font_weight': 700, 'text_color': col,
        'position': _v(c, 'position', [960, 230]), 'start': at, 'duration': dur,
        'animator': 'typewriter', 'anim_duration': _n(c, 'type_time', .9),
        if (c['parent'] != null) 'parent': c['parent'],
      })
      ..add({'op': 'update_layer', 'layer': id, 'blend': 'screen'})
      ..add({'op': 'add_effect', 'layer': id, 'effect': 'deep_glow', 'params': {'amount': 70, 'radius': 35, 'threshold': 5}})
      ..add({'op': 'add_effect', 'layer': id, 'effect': 'flicker', 'params': {'amount': 25}})
      ..add({'op': 'add_effect', 'layer': id, 'effect': 'glitch', 'id': '${id}_g', 'params': {'amount': 12}})
      ..add(_k(id, 'scale', at, [100, 100]))
      ..add(_k(id, 'scale', at + dur, [108, 108]))
      ..add({'op': 'add_sfx', 'kind': 'typewriter', 'time': at});
    final g = c['glitch_at'];
    if (g is num) {
      o
        ..add({'op': 'set_effect_param', 'layer': id, 'effect': '${id}_g', 'param': 'amount', 'value': 12, 'time': g - .1})
        ..add({'op': 'set_effect_param', 'layer': id, 'effect': '${id}_g', 'param': 'amount', 'value': 90, 'time': g + .2})
        ..add({'op': 'set_effect_param', 'layer': id, 'effect': '${id}_g', 'param': 'amount', 'value': 12, 'time': g + .6})
        ..add({'op': 'add_sfx', 'kind': 'glitch', 'time': g.toDouble()});
    }
    final sub = c['subtitle'];
    if (sub is String) {
      final pos = _v(c, 'position', [960, 230]);
      o
        ..add({
          'op': 'add_layer', 'type': 'text', 'id': '${id}_sub', 'text': sub, 'font': _s(c, 'font', 'Oswald'),
          'font_size': _n(c, 'size', 150) * .36, 'font_weight': 500, 'text_color': col,
          'position': [pos[0], pos[1] + _n(c, 'size', 150) * .7], 'start': at + .7, 'duration': dur - .7,
          'animator': 'typewriter', 'anim_duration': .8, if (c['parent'] != null) 'parent': c['parent'],
        })
        ..add({'op': 'update_layer', 'layer': '${id}_sub', 'blend': 'screen'});
    }
  }

  // ------------------------------------------------------------ glow_crack
  static void _glowCrack(Map<String, dynamic> c, List<Map<String, dynamic>> o) {
    final origin = _v(c, 'from', [960, 600]);
    final at = _n(c, 'at', 0), grow = _n(c, 'grow', 2.5), end = _n(c, 'until', at + grow + 2);
    final n = _n(c, 'branches', 4).round();
    final len = _n(c, 'length', 650);
    final rnd = math.Random((c['seed'] as num?)?.toInt() ?? 7);
    final col = _s(c, 'color', '#FF3B2F');
    for (int i = 0; i < n; i++) {
      final id = '${_id(c, 'crack')}_$i';
      final ang = -math.pi / 2 + (i - (n - 1) / 2) * (math.pi * .9 / math.max(1, n - 1)) + (rnd.nextDouble() - .5) * .3;
      final pts = <List<double>>[[origin[0], origin[1]]];
      var x = origin[0], y = origin[1];
      for (int s = 1; s <= 6; s++) {
        final a = ang + (rnd.nextDouble() - .5) * .9;
        x += math.cos(a) * len / 6;
        y += math.sin(a) * len / 6;
        pts.add([x, y]);
      }
      final t0 = at + i * .15;
      o
        ..add({
          'op': 'add_layer', 'type': 'shape', 'id': id, 'kind': 'path', 'points': pts, 'closed': false,
          'stroke': col, 'stroke_width': i == 0 ? 9 : 6, 'start': t0, 'duration': end - t0,
          if (c['parent'] != null) 'parent': c['parent'],
        })
        ..add({'op': 'add_effect', 'layer': id, 'effect': 'deep_glow', 'params': {'amount': 85, 'radius': 28, 'threshold': 5}})
        ..add(_k(id, 'trim', t0, [0, 0], 'ease_in'))
        ..add(_k(id, 'trim', t0 + grow, [0, 100]));
    }
    o
      ..add({'op': 'add_sfx', 'kind': 'ice_crash', 'time': at})
      ..add({'op': 'add_sfx', 'kind': 'impact', 'time': at + grow})
      ..add({'op': 'camera_shake', 'start': at + grow, 'duration': .3, 'amount': 15, 'style': 'impact'});
  }

  // ------------------------------------------------------------ screen_popout
  /// comp: the content comp; screen: [cx, cy] centre + scale (%) of the screen in this comp.
  static void _popout(Project p, Map<String, dynamic> c, double now, List<Map<String, dynamic>> o) {
    final content = c['comp'];
    if (content is! String) throw CommandError('screen_popout needs "comp" (the content to play)');
    final scr = _v(c, 'screen', [960, 540]);
    final sc = _n(c, 'scale', 20);
    final tin = _n(c, 'start', now), tpop = _n(c, 'pop_at', tin + 2), tfull = _n(c, 'full_at', tpop + .55);
    final tend = _n(c, 'end', tfull + 2);
    final id = _id(c, 'pop');
    o
      ..add({'op': 'add_layer', 'type': 'comp', 'id': '${id}_in', 'comp': content, 'position': scr, 'scale': [sc, sc], 'start': tin, 'duration': tpop + .18 - tin, if (c['parent'] != null) 'parent': c['parent']})
      ..add({'op': 'add_layer', 'type': 'comp', 'id': id, 'comp': content, 'is3d': true, 'position': scr, 'scale': [sc, sc], 'start': tpop, 'duration': tend - tpop, 'source_in': tpop - tin})
      ..add(_k(id, 'position', tpop, scr, 'ease_in_out'))
      ..add(_k(id, 'position', tfull, [p.editComp.width / 2, p.editComp.height / 2]))
      ..add(_k(id, 'scale', tpop, [sc, sc], 'ease_in_out'))
      ..add(_k(id, 'scale', tfull, [104, 104], 'ease_out'))
      ..add(_k(id, 'scale', tend, [109, 109]))
      ..add(_k(id, 'rotation', tpop, [0, 0, 0], 'ease_in_out'))
      ..add(_k(id, 'rotation', (tpop + tfull) / 2, [-10, 16, -2], 'ease_out'))
      ..add(_k(id, 'rotation', tfull, [0, 0, 0]))
      ..add({'op': 'add_effect', 'layer': id, 'effect': 'shadow', 'params': {'distance': 30, 'angle': 60, 'blur': 60, 'opacity': 70}})
      ..add({'op': 'add_sfx', 'kind': 'whoosh', 'time': tpop})
      ..add({'op': 'add_sfx', 'kind': 'braam', 'time': tfull - .2});
  }

  // ------------------------------------------------------------ object_wipe
  static void _objectWipe(Project p, Map<String, dynamic> c, List<Map<String, dynamic>> o) {
    final media = c['media'];
    if (media is! String) throw CommandError('object_wipe needs "media" (the object image)');
    final at = _n(c, 'at', 0); // the moment the object covers the frame = the swap
    final id = _id(c, 'wipe');
    final dirR = _s(c, 'direction', 'right') == 'right';
    final w = p.editComp.width;
    o
      ..add({'op': 'add_layer', 'type': 'image', 'id': id, 'media': media, 'fit': 'none', 'is3d': true,
        'position': [dirR ? -400 : w + 400, 560, -900], 'scale': [_n(c, 'scale', 70), _n(c, 'scale', 70)], 'start': at - .6, 'duration': 1.4})
      ..add(_k(id, 'position', at - .6, [dirR ? -400 : w + 400, 560, -900], 'ease_in'))
      ..add(_k(id, 'position', at, [w / 2, 540, -1050], 'ease_out'))
      ..add(_k(id, 'position', at + .8, [dirR ? w + 500 : -500, 520, -900]))
      ..add(_k(id, 'rotation', at - .6, [20, -70, -30], 'ease_in'))
      ..add(_k(id, 'rotation', at + .8, [-10, 40, 15]))
      ..add({'op': 'add_effect', 'layer': id, 'effect': 'motion_blur', 'params': {}})
      ..add({'op': 'add_sfx', 'kind': 'whoosh', 'time': at - .3});
    final outL = c['out'], inL = c['in'];
    if (outL is String) o.add({'op': 'trim_layer', 'layer': outL, 'out': at + .02});
    if (inL is String) o.add({'op': 'trim_layer', 'layer': inL, 'in': at - .02});
  }

  // ------------------------------------------------------------ report_page
  /// A news/report page built from live layers (editable text, no image needed):
  /// paper + masthead + headline + body lines + source + optional photo.
  /// Phrases in "highlights": [{phrase, at, style}] are marked on the spoken word.
  /// Everything is parented to a 3D null "<id>" (move / drop / turn the null).
  static void _reportPage(Map<String, dynamic> c, List<Map<String, dynamic>> o) {
    final id = _id(c, 'page');
    final start = _n(c, 'start', 0), dur = _n(c, 'duration', 6);
    final pos = _v(c, 'position', [960, 540, 0]);
    const pw = 1300.0, ph = 1700.0;
    final base = {'start': start, 'duration': dur, 'parent': id, 'is3d': true};
    o.add({'op': 'add_layer', 'type': 'null', 'id': id, 'is3d': true, 'position': pos,
      'scale': [_n(c, 'scale', 45), _n(c, 'scale', 45)], 'start': start, 'duration': dur});
    o
      ..add({...base, 'op': 'add_layer', 'type': 'shape', 'id': '${id}_paper', 'kind': 'rect', 'width': pw, 'height': ph,
        'fill': _s(c, 'paper', '#ECE5D6'), 'position': [0, 0]})
      ..add({'op': 'add_effect', 'layer': '${id}_paper', 'effect': 'paper', 'params': {'amount': 35}})
      ..add({'op': 'add_effect', 'layer': '${id}_paper', 'effect': 'shadow', 'params': {'distance': 24, 'angle': 120, 'blur': 40, 'opacity': 80}})
      ..add({...base, 'op': 'add_layer', 'type': 'shape', 'id': '${id}_mast', 'kind': 'rect', 'width': pw, 'height': 120,
        'fill': _s(c, 'mast_color', '#16223F'), 'position': [0, -ph / 2 + 60]});
    double left = -pw / 2 + 60;
    Map<String, dynamic> txt(String sid, String t, double x, double y, double size, String font, String col,
            {int weight = 400, double width = 1180}) =>
        {...base, 'op': 'add_layer', 'type': 'text', 'id': sid, 'text': t, 'font': font, 'font_size': size,
          'font_weight': weight, 'text_color': col, 'align': 'left', 'width': width, 'height': size * 1.5,
          'position': [x + width / 2, y + size * .75]};
    o.add(txt('${id}_m', _s(c, 'masthead', 'RADIO FREE ASIA'), left, -ph / 2 + 32, 52, 'Montserrat', '#FFFFFF', weight: 800, width: 800));
    o.add(txt('${id}_d', _s(c, 'date', ''), pw / 2 - 420, -ph / 2 + 44, 30, 'Montserrat', '#C8D2E6', weight: 700, width: 360));
    double y = -ph / 2 + 180;
    for (final h in (c['headline'] as String? ?? 'Headline').split('\n')) {
      o.add(txt('${id}_h${y.round()}', h, left, y, 74, 'Playfair Display', '#141414', weight: 800));
      y += 92;
    }
    final dek = c['dek'] as String?;
    if (dek != null) {
      o.add(txt('${id}_dek', dek, left, y + 6, 34, 'Playfair Display', '#50463C'));
      y += 80;
    }
    o.add({...base, 'op': 'add_layer', 'type': 'shape', 'id': '${id}_rule', 'kind': 'rect', 'width': pw - 120, 'height': 3, 'fill': '#3C3C3C', 'position': [0, y + 10]});
    y += 40;
    final photo = c['photo'] as String?;
    final bodyW = photo != null ? 700.0 : 1180.0;
    final lines = (c['body'] as List? ?? const []).map((e) => '$e').toList();
    const bs = 34.0, lh = 56.0;
    final bodyTop = y;
    for (int i = 0; i < lines.length; i++) {
      o.add(txt('${id}_b$i', lines[i], left, bodyTop + i * lh, bs, 'Playfair Display', '#28241F', width: bodyW));
    }
    if (photo != null) {
      final px = pw / 2 - 60 - 215, py = bodyTop + 260;
      o
        ..add({...base, 'op': 'add_layer', 'type': 'image', 'id': '${id}_photo', 'media': photo, 'fit': 'contain',
          'width': 430, 'height': 520, 'position': [px, py]})
        ..add(_k('${id}_photo', 'rotation', start, [0, 0, -3], 'hold'))
        ..add({'op': 'add_effect', 'layer': '${id}_photo', 'effect': 'shadow', 'params': {'distance': 12, 'angle': 120, 'blur': 18, 'opacity': 75}});
      final pat = c['photo_at'];
      if (pat is num) {
        o.add({'op': 'highlight_box', 'layer': id, 'id': '${id}_pf', 'style': 'glow_frame',
          'box': [px - 225, py - 270, px + 225, py + 270], 'at': pat, 'until': start + dur});
      }
    }
    o.add(txt('${id}_src', _s(c, 'source', 'Source: Radio Free Asia'), left, ph / 2 - 90, 26, 'Special Elite', '#5A5046'));
    // highlights on spoken phrases (approximate glyph width for the serif body)
    int k = 0;
    for (final hraw in (c['highlights'] as List? ?? const [])) {
      final h = Map<String, dynamic>.from(hraw as Map);
      final phrase = '${h['phrase']}';
      for (int i = 0; i < lines.length; i++) {
        final ix = lines[i].indexOf(phrase);
        if (ix < 0) continue;
        const cw = bs * .5;
        final x0 = left + ix * cw, x1 = x0 + phrase.length * cw;
        final yy = bodyTop + i * lh;
        o.add({'op': 'highlight_box', 'layer': id, 'id': '${id}_hl${k++}', 'box': [x0, yy, x1, yy + bs * 1.3],
          'at': h['at'] ?? start + 1, 'until': start + dur, 'style': h['style'] ?? 'marker'});
        if (h['frame'] == true) {
          o.add({'op': 'frame_on', 'layer': id, 'box': [x0 - 200, yy - 150, x1 + 200, yy + 200], 'at': (h['at'] as num) - .8});
        }
        break;
      }
    }
  }

  // ------------------------------------------------------------ nr_name_tag
  static void _nameTag(Map<String, dynamic> c, List<Map<String, dynamic>> o) {
    final id = _id(c, 'tag');
    final at = _n(c, 'at', 0), dur = _n(c, 'duration', 3);
    final pt = _v(c, 'point', [700, 500]); // what the tag points to
    final side = _s(c, 'side', 'right') == 'right' ? 1.0 : -1.0;
    final ex = pt[0] + side * 180, ey = pt[1] - 120;
    final col = _s(c, 'color', '#FFD400');
    o
      ..add({'op': 'add_layer', 'type': 'shape', 'id': '${id}_ln', 'kind': 'line', 'points': [pt, [ex, ey], [ex + side * 60, ey]],
        'stroke': col, 'stroke_width': 3, 'start': at, 'duration': dur})
      ..add(_k('${id}_ln', 'trim', at, [0, 0], 'ease_out'))
      ..add(_k('${id}_ln', 'trim', at + .4, [0, 100]))
      ..add({'op': 'add_layer', 'type': 'shape', 'id': '${id}_dot', 'kind': 'ellipse', 'width': 14, 'height': 14, 'fill': col, 'position': pt, 'start': at, 'duration': dur})
      ..add({'op': 'add_effect', 'layer': '${id}_dot', 'effect': 'deep_glow', 'params': {'amount': 60, 'radius': 14, 'threshold': 5}})
      ..add({'op': 'add_layer', 'type': 'text', 'id': '${id}_n', 'text': _s(c, 'name', 'NAME'), 'font': _s(c, 'font', 'Oswald'),
        'font_size': _n(c, 'size', 54), 'font_weight': 700, 'text_color': '#FFFFFF', 'shadow': true,
        'align': side > 0 ? 'left' : 'right', 'width': 900, 'height': 90,
        'position': [ex + side * (80 + 450), ey - 18], 'start': at + .3, 'duration': dur - .3, 'animator': 'typewriter', 'anim_duration': .5})
      ..add({'op': 'add_sfx', 'kind': 'tick', 'time': at + .3});
    final role = c['role'] as String?;
    if (role != null) {
      o.add({'op': 'add_layer', 'type': 'text', 'id': '${id}_r', 'text': role, 'font': 'Inter', 'font_size': _n(c, 'size', 54) * .48,
        'font_weight': 500, 'text_color': col, 'align': side > 0 ? 'left' : 'right', 'width': 900, 'height': 60,
        'position': [ex + side * (80 + 450), ey + 34], 'start': at + .55, 'duration': dur - .55, 'animator': 'fade_up', 'anim_duration': .4});
    }
  }

  // ------------------------------------------------------------ mood_look
  /// warm (freedom / outside world) | cold (North Korea) | danger (red) | noir.
  static void _mood(Project p, Map<String, dynamic> c, List<Map<String, dynamic>> o) {
    final id = _id(c, 'mood');
    final m = _s(c, 'mood', 'cold');
    final tints = {'warm': [255, 190, 120], 'cold': [90, 125, 175], 'danger': [200, 30, 30], 'noir': [128, 128, 128]};
    final sat = {'warm': 5, 'cold': -30, 'danger': -15, 'noir': -90}[m] ?? -20;
    o
      ..add({'op': 'add_layer', 'type': 'solid', 'id': id, 'adjustment': true, 'color': '#00000000',
        'start': _n(c, 'start', 0), 'duration': _n(c, 'duration', p.editComp.duration), 'index': 0})
      ..add({'op': 'add_effect', 'layer': id, 'effect': 'color', 'params': {'brightness': -5, 'contrast': 12, 'saturation': sat}})
      ..add({'op': 'add_effect', 'layer': id, 'effect': 'tint', 'params': {'color': tints[m] ?? tints['cold'], 'amount': _n(c, 'amount', 16)}})
      ..add({'op': 'add_effect', 'layer': id, 'effect': 'vignette', 'params': {'amount': 55, 'size': 60}})
      ..add({'op': 'add_effect', 'layer': id, 'effect': 'grain', 'params': {'amount': 14, 'size': 2}});
    if (m == 'danger') o.add({'op': 'add_effect', 'layer': id, 'effect': 'chromatic_aberration', 'params': {'amount': 20}});
  }

  // ------------------------------------------------------------ atmosphere_pack
  static void _atmos(Project p, Map<String, dynamic> c, List<Map<String, dynamic>> o) {
    final id = _id(c, 'atmos');
    final kind = _s(c, 'kind', 'dust');
    final start = _n(c, 'start', 0), dur = _n(c, 'duration', p.editComp.duration);
    o.add({'op': 'add_layer', 'type': 'solid', 'id': id, 'color': '#00000000', 'start': start, 'duration': dur, 'index': 0,
      if (c['parent'] != null) 'parent': c['parent']});
    switch (kind) {
      case 'snow':
        o.add({'op': 'add_effect', 'layer': id, 'effect': 'particles', 'params': {'kind': 'snow', 'amount': _n(c, 'amount', 50), 'speed': .6}});
        break;
      case 'haze':
        o.add({'op': 'add_effect', 'layer': id, 'effect': 'haze', 'params': {'amount': _n(c, 'amount', 30), 'color': _s(c, 'color', '#9AB0C8')}});
        break;
      case 'rays':
        o.add({'op': 'add_effect', 'layer': id, 'effect': 'light_rays', 'params': {'angle': _n(c, 'angle', 35), 'amount': _n(c, 'amount', 30), 'color': _s(c, 'color', '#FFD49A')}});
        o.add({'op': 'add_effect', 'layer': id, 'effect': 'particles', 'params': {'kind': 'dust', 'amount': 30, 'speed': .3}});
        break;
      default:
        o.add({'op': 'add_effect', 'layer': id, 'effect': 'particles', 'params': {'kind': 'dust', 'amount': _n(c, 'amount', 35), 'speed': .3}});
    }
  }

  // ------------------------------------------------------------ map_flows
  /// Several glowing streams (smuggling routes, influence) into a point, each with a
  /// moving object on it; optional border wall that lights up red and scatters them.
  static void _mapFlows(Map<String, dynamic> c, List<Map<String, dynamic>> o) {
    final to = _v(c, 'to', [960, 560]);
    final at = _n(c, 'at', 0), draw = _n(c, 'draw', 1.4), end = _n(c, 'until', at + 4);
    final col = _s(c, 'color', '#FFB45A');
    final froms = (c['from'] as List? ?? const [[0, 300], [0, 780], [1920, 820]]);
    int i = 0;
    for (final f in froms) {
      final a = (f as List).map((e) => (e as num).toDouble()).toList();
      final mid = [(a[0] + to[0]) / 2, (a[1] + to[1]) / 2 - 120];
      final id = '${_id(c, 'flow')}_$i';
      final t0 = at + i * .2;
      o
        ..add({'op': 'add_layer', 'type': 'shape', 'id': id, 'kind': 'path', 'points': [a, mid, to], 'smooth': true, 'closed': false,
          'stroke': col, 'stroke_width': 8, 'start': t0, 'duration': end - t0, if (c['parent'] != null) 'parent': c['parent']})
        ..add({'op': 'add_effect', 'layer': id, 'effect': 'deep_glow', 'params': {'amount': 70, 'radius': 28, 'threshold': 5}})
        ..add(_k(id, 'trim', t0, [0, 0], 'ease_out'))
        ..add(_k(id, 'trim', t0 + draw, [0, 100]));
      final media = c['object'];
      if (media is String) {
        final oid = '${id}_obj';
        o
          ..add({'op': 'add_layer', 'type': 'image', 'id': oid, 'media': media, 'fit': 'none', 'scale': [_n(c, 'object_scale', 8), _n(c, 'object_scale', 8)],
            'position': [0, 0], 'start': t0, 'duration': draw + .3, if (c['parent'] != null) 'parent': c['parent']})
          ..add({'op': 'update_layer', 'layer': oid, 'path': {'points': [a, mid, to], 'smooth': true}})
          ..add(_k(oid, 'path_progress', t0, [0], 'ease_out'))
          ..add(_k(oid, 'path_progress', t0 + draw, [100]));
      }
      i++;
    }
    final wall = c['wall_at'];
    if (wall is num) {
      final id = '${_id(c, 'border')}_wall';
      o
        ..add({'op': 'add_layer', 'type': 'shape', 'id': id, 'kind': 'ellipse', 'width': _n(c, 'wall_size', 560), 'height': _n(c, 'wall_size', 560) * 1.25,
          'fill': 'none', 'stroke': '#FF2A2A', 'stroke_width': 12, 'position': to, 'start': wall.toDouble(), 'duration': end - wall,
          if (c['parent'] != null) 'parent': c['parent']})
        ..add({'op': 'add_effect', 'layer': id, 'effect': 'deep_glow', 'params': {'amount': 90, 'radius': 40, 'threshold': 5}})
        ..add(_k(id, 'scale', wall.toDouble(), [118, 118], 'ease_out'))
        ..add(_k(id, 'scale', wall.toDouble() + .4, [100, 100]))
        ..add({'op': 'add_sfx', 'kind': 'impact', 'time': wall.toDouble()});
    }
    o.add({'op': 'add_sfx', 'kind': 'swoosh_long', 'time': at});
  }
}
