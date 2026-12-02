import 'dart:convert';
import 'dart:math' as math;

import '../engine/looks_math.dart';
import '../model/anim_prop.dart';
import '../model/effects_catalog.dart';
import '../model/layer.dart';
import '../model/project.dart';
import 'edit_commands.dart';

/// v4-looks: saved looks, built-in documentary looks, look → layers below,
/// shape repeater and full-frame overlays.
///
///   save_look {name, from: layer}              — the layer's effect stack, stored in the project
///   apply_look {name, layers?: [ids], start?, duration?, amount?, id?}
///                                              — no layers: a full-frame adjustment layer at the top
///   list_looks {}                              — built-in + saved look names (JSON in the log)
///   delete_look {name}
///   apply_look_to_below {layer, layers?: [ids], remove?: false}
///                                              — copies a layer's effects onto the layers below it
///   repeater {layer, copies 5, offset [80,0], rotation 0, scale 100, opacity_end 100, stagger 0}
///   add_overlay {kind, blend?, amount?, start?, duration?, fade 0.4, id?}
///
/// All run inside the dispatcher: atomic, one undo step.
class LooksCommands {
  static const ops = ['save_look', 'apply_look', 'list_looks', 'delete_look', 'apply_look_to_below', 'repeater', 'add_overlay'];

  static const overlayKinds = ['light_leak', 'film_burn', 'vhs', 'grain_heavy', 'bokeh', 'embers', 'smoke_drift', 'cloud_clear'];

  /// Effects never carried by a look (they belong to one layer's geometry / keying).
  static const _notLook = {'contact_shadow', 'chroma_key'};

  /// The 8 built-in documentary looks: effect type → param values.
  static const Map<String, List<(String, Map<String, List<double>>)>> builtins = {
    'archive_warm': [
      ('curves', {'master': [8, 28, 52, 74, 92]}),
      ('grade', {'lift': [4, 2, -2], 'gain': [108, 100, 86], 'saturation': [-30], 'contrast': [6]}),
      ('grain', {'amount': [24], 'size': [2]}),
      ('dust_scratches', {'dust': [30], 'hairs': [15], 'scratches': [20], 'fps': [12]}),
      ('vignette', {'amount': [50], 'size': [60]}),
    ],
    'cold_case': [
      ('curves', {'master': [2, 20, 48, 76, 96], 'blue': [6, 28, 52, 76, 98]}),
      ('grade', {'lift': [-2, 0, 4], 'gain': [92, 98, 110], 'saturation': [-45], 'contrast': [14]}),
      ('vignette', {'amount': [62], 'size': [56]}),
      ('grain', {'amount': [16], 'size': [2]}),
    ],
    'newsroom': [
      ('curves', {'master': [3, 24, 50, 77, 98]}),
      ('grade', {'lift': [0, 0, 2], 'gain': [100, 101, 104], 'saturation': [-8], 'contrast': [10]}),
      ('chromatic_aberration', {'amount': [6]}),
      ('vignette', {'amount': [30], 'size': [68]}),
    ],
    'night_ops': [
      ('curves', {'master': [0, 14, 40, 70, 94], 'green': [4, 30, 56, 80, 100]}),
      ('grade', {'lift': [-4, 2, -3], 'gain': [82, 108, 86], 'saturation': [-50], 'contrast': [24]}),
      ('grain', {'amount': [38], 'size': [2]}),
      ('vignette', {'amount': [70], 'size': [52]}),
    ],
    'parchment': [
      ('duotone', {'dark': [44, 28, 16], 'light': [244, 228, 196], 'amount': [72]}),
      ('paper', {'amount': [55]}),
      ('grain', {'amount': [18], 'size': [2]}),
      ('vignette', {'amount': [55], 'size': [58]}),
    ],
    'red_alert': [
      ('color_keep', {'color': [214, 30, 36], 'tolerance': [28], 'softness': [35], 'boost': [25], 'amount': [100]}),
      ('curves', {'master': [0, 20, 50, 80, 100]}),
      ('vignette', {'amount': [60], 'size': [56]}),
      ('grain', {'amount': [18], 'size': [2]}),
    ],
    'teal_orange': [
      ('curves', {'master': [2, 22, 50, 78, 98], 'red': [0, 24, 52, 78, 100], 'blue': [8, 28, 50, 72, 94]}),
      ('grade', {'lift': [-4, 1, 6], 'gain': [114, 102, 88], 'saturation': [12], 'contrast': [14]}),
      ('vignette', {'amount': [42], 'size': [62]}),
    ],
    'mono_ink': [
      ('mono', {'amount': [100]}),
      ('curves', {'master': [0, 12, 50, 88, 100]}),
      ('grain', {'amount': [28], 'size': [2]}),
      ('vignette', {'amount': [55], 'size': [58]}),
    ],
  };

  static void run(Project p, Map<String, dynamic> c, double now, CommandResult r, void Function(Map<String, dynamic>) exec) {
    switch (c['op']) {
      case 'save_look':
        saveLook(p, c, r);
        break;
      case 'apply_look':
        applyLook(p, c, r);
        break;
      case 'list_looks':
        r.log.add(jsonEncode({'builtin': builtins.keys.toList(), 'saved': p.looks.keys.toList()}));
        break;
      case 'delete_look':
        final name = _name(c);
        if (p.looks.remove(name) == null) r.log.add('No saved look "$name" in this project');
        break;
      case 'apply_look_to_below':
        applyToBelow(p, c, r, exec);
        break;
      case 'repeater':
        repeater(p, c, r);
        break;
      case 'add_overlay':
        overlay(p, c, r, exec);
        break;
    }
  }

  // ------------------------------------------------------------- helpers

  static String _name(Map<String, dynamic> c) {
    final n = '${c['name'] ?? ''}'.trim();
    if (n.isEmpty) throw CommandError('${c['op']} needs a "name"');
    return n;
  }

  static double? _num(Map<String, dynamic> c, String k) {
    final v = c[k];
    if (v == null) return null;
    if (v is num) return v.toDouble();
    throw CommandError('"$k" must be a number');
  }

  static Layer _layer(Composition comp, dynamic id, [String what = 'layer']) {
    if (id is! String) throw CommandError('Missing "$what" layer id');
    final l = comp.layerById(id);
    if (l == null) throw CommandError('No layer "$id". Layers: ${comp.layers.map((l) => '${l.id} (${l.name})').join(', ')}');
    return l;
  }

  static List<String> _ids(dynamic v) => v is List ? [for (final e in v) '$e'] : (v is String ? [v] : const <String>[]);

  static String _uniqueId(Composition comp, String base) {
    if (comp.layerById(base) == null) return base;
    for (int i = 2;; i++) {
      final id = '${base}_$i';
      if (comp.layerById(id) == null) return id;
    }
  }

  static bool _visual(Layer l) => l.type != LayerType.audio && l.type != LayerType.nullObject && !l.adjustment;

  /// Replaces the effects of [l] that have the same type as [e], then adds [e].
  static void _put(Layer l, Effect e) {
    l.effects.removeWhere((x) => x.type == e.type);
    l.effects.add(e);
  }

  // --------------------------------------------------------------- looks

  /// The effects of look [name] (built-in or saved) with fresh ids, keyframes
  /// relative to 0.
  static List<Effect> lookEffects(Project p, String name) {
    final b = builtins[name];
    if (b != null) {
      final out = <Effect>[];
      for (final (type, params) in b) {
        final e = EffectsCatalog.create(type, Ids.next('fx'));
        params.forEach((k, v) => e.params[k]!.staticValue = List.of(v));
        out.add(e);
      }
      return out;
    }
    final saved = p.looks[name];
    if (saved is! Map || saved['effects'] is! List) {
      throw CommandError('No look "$name". Built-in: ${builtins.keys.join(', ')}. '
          'Saved: ${p.looks.isEmpty ? '(none)' : p.looks.keys.join(', ')}');
    }
    return [
      for (final j in saved['effects'] as List) Effect.fromJson(Map<String, dynamic>.from(j as Map))..id = Ids.next('fx'),
    ];
  }

  static void saveLook(Project p, Map<String, dynamic> c, CommandResult r) {
    final name = _name(c);
    if (builtins.containsKey(name)) throw CommandError('"$name" is a built-in look: save under another name');
    final l = _layer(p.editComp, c['from'] ?? c['layer'], 'from');
    final fx = <dynamic>[];
    for (final e in l.effects) {
      if (_notLook.contains(e.type)) continue;
      final copy = e.copy();
      for (final ap in copy.params.values) {
        ap.shift(-l.start);
      }
      fx.add(jsonDecode(jsonEncode(copy.toJson())));
    }
    if (fx.isEmpty) throw CommandError('Layer "${l.id}" has no effects to save as a look');
    p.looks[name] = {'source': l.name, 'effects': fx};
    r.log.add('Saved look "$name" (${fx.length} effects from ${l.id})');
  }

  static void applyLook(Project p, Map<String, dynamic> c, CommandResult r) {
    final comp = p.editComp;
    final name = _name(c);
    lookEffects(p, name); // validates the name before anything changes
    final ids = _ids(c['layers'] ?? c['layer']);
    if (ids.isEmpty) {
      // A full-frame adjustment layer at the top: the look acts on everything below it.
      final start = _num(c, 'start') ?? 0;
      final dur = _num(c, 'duration') ?? math.max(comp.frameDuration, comp.duration - start);
      final id = (c['id'] as String?) ?? 'look_$name';
      final old = comp.layerById(id);
      if (old != null) {
        if (!old.adjustment) throw CommandError('Layer id "$id" is taken by a layer that is not a look');
        comp.layers.remove(old);
      }
      final l = Layer(
        id: id, name: 'Look: $name', type: LayerType.solid, start: start, duration: math.max(comp.frameDuration, dur),
        width: comp.width, height: comp.height, color: 0x00000000,
      )..adjustment = true;
      l.prop(Props.position).staticValue = [comp.width / 2, comp.height / 2, 0];
      final amount = _num(c, 'amount');
      if (amount != null) l.prop(Props.opacity).staticValue = [amount.clamp(0.0, 100.0).toDouble()];
      for (final e in lookEffects(p, name)) {
        for (final ap in e.params.values) {
          ap.shift(start);
        }
        l.effects.add(e);
      }
      comp.layers.insert(0, l);
      if (l.end > comp.duration) comp.duration = l.end;
      r.createdIds.add(id);
      r.log.add('Look "$name" on adjustment layer "$id" (affects every layer below it)');
      return;
    }
    for (final lid in ids) {
      final l = _layer(comp, lid);
      final t = _num(c, 'start') ?? l.start;
      for (final e in lookEffects(p, name)) {
        for (final ap in e.params.values) {
          ap.shift(t);
        }
        _put(l, e);
      }
    }
    r.log.add('Look "$name" on ${ids.join(', ')}');
  }

  /// Copies [layer]'s effects onto the layers below it that overlap it in time
  /// (or onto `layers`). Effects keep their keyframe times (comp time).
  static void applyToBelow(Project p, Map<String, dynamic> c, CommandResult r, void Function(Map<String, dynamic>) exec) {
    final comp = p.editComp;
    final src = _layer(comp, c['layer']);
    final fx = [for (final e in src.effects) if (!_notLook.contains(e.type)) e];
    if (fx.isEmpty) throw CommandError('Layer "${src.id}" has no effects to copy');
    final listed = _ids(c['layers']);
    final List<Layer> targets;
    if (listed.isNotEmpty) {
      targets = [for (final id in listed) _layer(comp, id)];
    } else {
      final idx = comp.indexOf(src.id);
      targets = [
        for (final l in comp.layers.skip(idx + 1))
          if (_visual(l) && l.start < src.end && l.end > src.start) l,
      ];
    }
    targets.removeWhere((l) => l.id == src.id);
    if (targets.isEmpty) throw CommandError('No visual layers below "${src.id}" during its time');
    for (final l in targets) {
      for (final e in fx) {
        _put(l, e.copy()..id = Ids.next('fx'));
      }
    }
    r.log.add('Copied ${fx.length} effects of ${src.id} onto ${targets.map((l) => l.id).join(', ')}');
    if (c['remove'] == true) exec({'op': 'remove_layer', 'layer': src.id});
  }

  // ------------------------------------------------------------ repeater

  static void _map(AnimProp? a, List<double> Function(List<double>) f) {
    if (a == null) return;
    a.staticValue = f(a.staticValue);
    for (final k in a.keyframes) {
      k.value = f(k.value);
    }
  }

  /// Copies of a layer with compounding offset / rotation / scale and an
  /// opacity ramp (the After Effects shape repeater, as real layers under the
  /// original, ids "<layer>_rep1", "_rep2"…). Running it again replaces them.
  static void repeater(Project p, Map<String, dynamic> c, CommandResult r) {
    final comp = p.editComp;
    final src = _layer(comp, c['layer']);
    final copies = (_num(c, 'copies') ?? 5).round().clamp(2, 60).toInt();
    final ov = c['offset'];
    final List<double> offset;
    if (ov == null) {
      offset = const [80.0, 0.0];
    } else if (ov is List && ov.isNotEmpty && ov.every((e) => e is num)) {
      offset = [for (final e in ov) (e as num).toDouble()];
    } else {
      throw CommandError('"offset" must be [x, y] in px');
    }
    final rot = _num(c, 'rotation') ?? 0;
    final scale = (_num(c, 'scale') ?? 100).clamp(1.0, 400.0).toDouble();
    final opEnd = (_num(c, 'opacity_end') ?? 100).clamp(0.0, 100.0).toDouble();
    final stagger = math.max(0.0, _num(c, 'stagger') ?? 0);
    final prefix = '${src.id}_rep';
    comp.layers.removeWhere((l) => l.id.startsWith(prefix) && int.tryParse(l.id.substring(prefix.length)) != null);
    final at = comp.indexOf(src.id);
    for (int i = 1; i < copies; i++) {
      final (dx, dy, dr, k) = LooksMath.repeaterStep(i, offset, rot, scale);
      final op = LooksMath.repeaterOpacity(i, copies, opEnd);
      final d = src.copy(newId: '$prefix$i')..name = '${src.name} rep $i';
      _map(d.props[Props.position], (v) => v.length < 2 ? v : [v[0] + dx, v[1] + dy, ...v.skip(2)]);
      _map(d.props[Props.rotation], (v) => v.length < 3 ? v : [v[0], v[1], v[2] + dr]);
      _map(d.props[Props.scale], (v) => v.length < 2 ? v : [v[0] * k, v[1] * k, ...v.skip(2)]);
      _map(d.props[Props.opacity], (v) => v.isEmpty ? v : [v[0] * op, ...v.skip(1)]);
      if (stagger > 0) d.moveTo(d.start + i * stagger);
      comp.layers.insert(at + i, d);
      if (d.end > comp.duration) comp.duration = d.end;
      r.createdIds.add(d.id);
    }
    r.log.add('Repeater: ${copies - 1} copies of ${src.id} under it');
  }

  /// `taper` on add_layer / update_layer (shape stroke): a % for both ends,
  /// [start %, end %], or 0 / false / "none" to remove.
  static List<double> taper(dynamic v) {
    if (v == false || v == 'none') return <double>[];
    if (v is num) {
      final t = v.toDouble().clamp(0.0, 100.0).toDouble();
      return t <= 0 ? <double>[] : [t, t];
    }
    if (v is List && v.length >= 2 && v[0] is num && v[1] is num) {
      final a = (v[0] as num).toDouble().clamp(0.0, 100.0).toDouble(), b = (v[1] as num).toDouble().clamp(0.0, 100.0).toDouble();
      return a <= 0 && b <= 0 ? <double>[] : [a, b];
    }
    throw CommandError('"taper" must be a % (both ends), [start %, end %] or "none"');
  }

  // ------------------------------------------------------------- overlays

  /// A full-frame overlay layer at the top built from existing effects
  /// (particles, light leak, grain, CRT…) with a blend mode and a fade in/out.
  static void overlay(Project p, Map<String, dynamic> c, CommandResult r, void Function(Map<String, dynamic>) exec) {
    final comp = p.editComp;
    final kind = '${c['kind'] ?? 'light_leak'}';
    if (!overlayKinds.contains(kind)) throw CommandError('Unknown overlay "$kind". Use ${overlayKinds.join(', ')}');
    final start = _num(c, 'start') ?? 0;
    final dur = math.max(comp.frameDuration, _num(c, 'duration') ?? (comp.duration - start));
    final end = start + dur;
    const defaults = {
      'light_leak': 55.0, 'film_burn': 70.0, 'vhs': 60.0, 'grain_heavy': 60.0, 'bokeh': 50.0, 'embers': 60.0,
      'smoke_drift': 45.0, 'cloud_clear': 100.0,
    };
    final a = (_num(c, 'amount') ?? defaults[kind]!).clamp(0.0, 100.0).toDouble();
    final id = (c['id'] as String?) ?? _uniqueId(comp, 'overlay_$kind');
    final vhs = kind == 'vhs';
    const blends = {
      'light_leak': 'screen', 'film_burn': 'add', 'vhs': 'normal', 'grain_heavy': 'overlay', 'bokeh': 'screen', 'embers': 'add',
      'smoke_drift': 'screen', 'cloud_clear': 'normal',
    };
    final blend = c['blend'] ?? blends[kind];
    final out = <Map<String, dynamic>>[
      {
        'op': 'add_layer', 'type': 'solid', 'id': id, 'name': 'Overlay: $kind', 'color': '#00000000', 'start': start, 'duration': dur,
        'index': 0, if (vhs) 'adjustment': true,
      },
    ];
    Map<String, dynamic> fx(String effect, Map<String, dynamic> params, [String? suffix]) =>
        {'op': 'add_effect', 'layer': id, 'effect': effect, 'id': '${id}_${suffix ?? effect}', 'params': params};
    switch (kind) {
      case 'light_leak':
        out.add(fx('light_leak', {'amount': a, 'speed': 0.8}));
        break;
      case 'film_burn':
        out
          ..add(fx('light_leak', {'amount': a, 'speed': 2.6}))
          ..add(fx('flicker', {'amount': 35}));
        break;
      case 'vhs':
        out
          ..add(fx('color', {'brightness': 0, 'contrast': 8, 'saturation': -20}))
          ..add(fx('tv_scan', {'lines': a * 0.5, 'pitch': 3, 'split': a * 0.5, 'roll': a * 0.6, 'speed': 1}))
          ..add(fx('chromatic_aberration', {'amount': a * 0.3}))
          ..add(fx('grain', {'amount': a * 0.35, 'size': 2}));
        break;
      case 'grain_heavy':
        out.add(fx('grain', {'amount': a, 'size': 3}));
        break;
      case 'bokeh':
        out.add(fx('particles', {'kind': 'bokeh', 'amount': a, 'speed': 0.5, 'color': '#FFD9A0'}));
        break;
      case 'embers':
        out
          ..add(fx('particles', {'kind': 'dust', 'amount': a, 'speed': 2.2, 'color': '#FF8A2A'}))
          ..add(fx('deep_glow', {'amount': 70, 'radius': 10, 'threshold': 5}));
        break;
      case 'smoke_drift':
        out.add(fx('particles', {'kind': 'smoke', 'amount': a, 'speed': 0.5, 'color': '#D8D8D8'}));
        break;
      case 'cloud_clear':
        out
          ..add(fx('particles', {'kind': 'clouds', 'amount': a, 'speed': 3, 'color': '#FFFFFF'}, 'clouds'))
          ..add({'op': 'set_keyframe', 'target': id, 'effect': '${id}_clouds', 'prop': 'amount', 'time': start, 'value': [a]})
          ..add({'op': 'set_keyframe', 'target': id, 'effect': '${id}_clouds', 'prop': 'amount', 'time': end, 'value': [0], 'ease': 'ease_in'});
        break;
    }
    if (!vhs && blend != null && blend != 'normal') out.add({'op': 'update_layer', 'layer': id, 'blend': blend});
    final fade = math.min(_num(c, 'fade') ?? 0.4, dur / 3);
    if (fade > 0.001) {
      out
        ..add({'op': 'set_keyframe', 'target': id, 'prop': 'opacity', 'time': start, 'value': [0]})
        ..add({'op': 'set_keyframe', 'target': id, 'prop': 'opacity', 'time': start + fade, 'value': [100]})
        ..add({'op': 'set_keyframe', 'target': id, 'prop': 'opacity', 'time': end - fade, 'value': [100]})
        ..add({'op': 'set_keyframe', 'target': id, 'prop': 'opacity', 'time': end, 'value': [0]});
    }
    for (final cmd in out) {
      exec(cmd);
    }
  }
}
