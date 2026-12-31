import 'dart:math' as math;

import '../../audio/auto_mix.dart';
import '../model/anim_prop.dart';
import '../model/effects_catalog.dart';
import '../model/layer.dart';
import '../model/project.dart';
import 'edit_commands.dart';

/// win-60: one-click looks, scene lock, scene length, sources and credits.
///
///   glow_behind {layer | layers, color?, amount?, size?, x?, y?, rim?, remove?}
///   edge_light  {layer | layers, color?, width?, speed?, length?, glow?, base?, remove?}
///   my_look     {layers | scene: true, look?: {background, hero, text}, role?: auto|background|hero|text, remove?}
///   lock_scene / unlock_scene {layer: a comp layer | comp: id}
///   fit_scene   {layer, duration, ripple?: true, sounds?: true}
///   add_source  {text, layer?, start?, duration?, corner?}
///   credits_list {add?: true, start?, duration?, title?}
class Win60Commands {
  static const ops = ['glow_behind', 'edge_light', 'my_look', 'lock_scene', 'unlock_scene', 'fit_scene', 'add_source', 'credits_list'];

  static void run(Project p, Map<String, dynamic> c, double now, CommandResult r, void Function(Map<String, dynamic>) exec) {
    switch (c['op']) {
      case 'glow_behind':
        _effectOn(p, c, r, 'aura', const ['color', 'amount', 'size', 'x', 'y', 'rim', 'rim_color', 'breathe', 'grow'], exec);
      case 'edge_light':
        _effectOn(p, c, r, 'edge_light', const ['color', 'width', 'speed', 'length', 'glow', 'base'], exec);
      case 'my_look':
        MyLook.apply(p, c, r, exec);
      case 'lock_scene':
      case 'unlock_scene':
        final comp = _scene(p, c);
        comp.locked = c['op'] == 'lock_scene';
        r.log.add('${comp.locked ? 'Locked' : 'Unlocked'} scene ${comp.name} (${comp.id})');
      case 'fit_scene':
        fitScene(p, c, r);
      case 'add_source':
        _addSource(p, c, now, r, exec);
      case 'credits_list':
        _credits(p, c, r, exec);
    }
  }

  // ------------------------------------------------------------- helpers

  static Layer _layer(Composition comp, Object? id) {
    final l = id is String ? comp.layerById(id) : null;
    if (l == null) throw CommandError('No layer "$id" in ${comp.name}');
    return l;
  }

  static List<String> _ids(Map<String, dynamic> c) {
    final v = c['layers'] ?? c['layer'];
    return v is List ? [for (final e in v) '$e'] : (v is String ? [v] : const []);
  }

  static double? _num(Map<String, dynamic> c, String k) {
    final v = c[k];
    if (v == null) return null;
    if (v is num) return v.toDouble();
    throw CommandError('"$k" must be a number');
  }

  /// One effect of [type] on each named layer: a second call changes it, remove: true takes it off.
  static void _effectOn(Project p, Map<String, dynamic> c, CommandResult r, String type, List<String> keys, void Function(Map<String, dynamic>) exec) {
    final comp = p.editComp;
    final ids = _ids(c);
    if (ids.isEmpty) throw CommandError('${c['op']} needs "layer" or "layers"');
    for (final id in ids) {
      final l = _layer(comp, id);
      if (l.type == LayerType.audio || l.type == LayerType.nullObject || l.adjustment) {
        if (ids.length == 1) throw CommandError('"${l.name}" has no picture to light');
        continue;
      }
      final old = l.effects.where((e) => e.type == type).firstOrNull;
      if (c['remove'] == true) {
        l.effects.removeWhere((e) => e.type == type);
        continue;
      }
      final params = {for (final k in keys) if (c[k] != null) k: c[k]};
      if (old == null) {
        exec({'op': 'add_effect', 'layer': id, 'effect': type, if (params.isNotEmpty) 'params': params});
      } else {
        params.forEach((k, v) => exec({'op': 'set_effect_param', 'layer': id, 'effect': old.id, 'param': k, 'value': v}));
      }
    }
    r.log.add('${EffectsCatalog.byType(type)?.label ?? type}: ${ids.length} layer(s)${c['remove'] == true ? ' cleared' : ''}');
  }

  // ---------------------------------------------------------------- lock

  static Composition _scene(Project p, Map<String, dynamic> c) {
    final id = c['comp'];
    if (id != null) {
      final comp = p.compById('$id');
      if (comp == null) throw CommandError('No comp "$id"');
      return comp;
    }
    final l = _layer(p.editComp, c['layer']);
    final comp = l.type == LayerType.comp ? p.comps[l.compId] : null;
    if (comp == null) throw CommandError('"${l.name}" is not a scene (comp). Precompose its layers first, then lock it.');
    return comp;
  }

  static const _free = {
    'select', 'open_comp', 'set_active_comp', 'batch', 'for_layers', 'lock_scene', 'unlock_scene', 'set_view_layout', 'list_transitions',
    'list_patterns', 'suggest_patterns', 'list_ease_presets', 'list_markers', 'list_looks', 'save_look', 'credits_list', 'save_shot', 'save_recipe',
  };

  /// What may still be done with a locked scene's own layer: move it in time or in the stack.
  static const _moves = {'op', 'layer', 'start', 'track', 'name', 'locked', 'visible'};

  /// Ids of every locked comp and the comps inside them.
  static Set<String> lockedComps(Project p) {
    final out = <String>{};
    void walk(Composition c) {
      if (!out.add(c.id)) return;
      for (final l in c.layers) {
        final n = l.type == LayerType.comp ? p.comps[l.compId] : null;
        if (n != null) walk(n);
      }
    }

    if (p.main.locked) walk(p.main);
    for (final c in p.comps.values) {
      if (c.locked) walk(c);
    }
    return out;
  }

  /// Throws when [c] would change a scene the user locked.
  static void guard(Project p, Map<String, dynamic> c) {
    if (!p.main.locked && !p.comps.values.any((x) => x.locked)) return;
    final op = '${c['op']}';
    if (_free.contains(op)) return;
    final locked = lockedComps(p);
    Never no(Composition x) => throw CommandError('Scene "${x.name}" is locked: the user likes it as it is, so nothing was changed. '
        'Ask before {"op":"unlock_scene","comp":"${x.id}"}.');
    final comp = p.editComp;
    if (locked.contains(comp.id)) no(comp);
    if (op == 'remove_comp' && locked.contains('${c['comp'] ?? c['id']}')) no(p.compById('${c['comp'] ?? c['id']}')!);
    if (op == 'reorder_layer' || op == 'shift_time') return;
    for (final id in {..._ids(c), if (c['target'] is String) '${c['target']}'}) {
      final l = comp.layerById(id);
      if (l == null || l.type != LayerType.comp || !locked.contains(l.compId)) continue;
      if (op == 'update_layer' && c.keys.every(_moves.contains)) continue;
      no(p.comps[l.compId]!);
    }
  }

  // ---------------------------------------------------------- scene length

  /// Plays scene [layer] in [duration] seconds: everything inside runs faster
  /// or slower, its sounds go along, and what comes after moves up or down.
  static void fitScene(Project p, Map<String, dynamic> c, CommandResult r) {
    final comp = p.editComp;
    final l = _layer(comp, c['layer']);
    final want = _num(c, 'duration');
    if (want == null || want < 0.2) throw CommandError('fit_scene needs "duration" (seconds, at least 0.2)');
    if (l.type == LayerType.audio) throw CommandError('"${l.name}" is a sound, not a scene');
    final from = l.start, oldEnd = l.end, k = want / l.duration;
    if ((k - 1).abs() < 1e-4) return;
    if (k < 0.25 || k > 4) throw CommandError('That is ${k.toStringAsFixed(1)} times its length: cut or build the scene again instead');
    final by = want - l.duration;
    double inside(double t) => from + (t - from) * k;
    final timed = l.type == LayerType.comp || l.type == LayerType.video;
    if (timed) {
      l.speed /= k;
      l.duration = want;
      _stretchKeys(l, inside);
    } else {
      _stretchKeys(l, inside);
      l.duration = want;
    }
    bool stays(Layer o) => o.type == LayerType.audio && const {'voice', 'music', 'ambience'}.contains(_role(p, o));
    for (final o in comp.layers) {
      if (o == l || stays(o)) continue;
      if (o.start >= oldEnd - 1e-3) {
        if (c['ripple'] != false) o.moveTo(o.start + by);
      } else if (o.type == LayerType.audio && o.start >= from - 0.35 && c['sounds'] != false) {
        if (o.start > from) o.moveTo(inside(o.start)); // the sound keeps its own speed
      }
    }
    for (final m in comp.markers) {
      if (RegExp(r'^L\d+$').hasMatch(m.label)) continue; // lines of the voice stay
      if (m.time >= oldEnd - 1e-3) {
        if (c['ripple'] != false) m.time += by;
      } else if (m.time > from) {
        m.time = inside(m.time);
      }
    }
    if (c['ripple'] != false) comp.duration = math.max(comp.contentEnd, comp.duration + by);
    if (comp.duration < l.end) comp.duration = l.end;
    r.log.add('${l.name}: ${(want - by).toStringAsFixed(2)} s → ${want.toStringAsFixed(2)} s${k < 0.7 || k > 1.5 ? ' (a big change: look at it)' : ''}');
  }

  /// A short sound without a known name counts as an effect that belongs to its scene.
  static String _role(Project p, Layer l) {
    final role = AutoMix.roleOf(p, l);
    return role == 'music' && l.duration < 8 && !'${l.name} ${p.media[l.mediaId]?.name ?? ''}'.toLowerCase().contains('music') ? 'sfx' : role;
  }

  static void _stretchKeys(Layer l, double Function(double) f) {
    void one(AnimProp a) {
      for (final k in a.keyframes) {
        k.time = f(k.time);
      }
    }

    l.props.values.forEach(one);
    for (final e in l.effects) {
      e.params.values.forEach(one);
    }
    for (final m in l.masks) {
      m.props.values.forEach(one);
    }
  }

  // ------------------------------------------------------- source, credits

  static void _addSource(Project p, Map<String, dynamic> c, double now, CommandResult r, void Function(Map<String, dynamic>) exec) {
    final comp = p.editComp;
    var text = '${c['text'] ?? ''}'.trim();
    if (text.isEmpty) throw CommandError('add_source needs "text", e.g. "The Daily Harbour, 12 May 1961"');
    if (!_isSource(text)) text = 'Source: $text';
    final on = c['layer'] == null ? null : _layer(comp, c['layer']);
    final start = _num(c, 'start') ?? on?.start ?? now;
    final dur = _num(c, 'duration') ?? (on == null ? 5.0 : math.max(0.5, on.end - start));
    final corner = '${c['corner'] ?? 'bottom_left'}';
    final right = corner.endsWith('right'), top = corner.startsWith('top');
    final id = '${c['id'] ?? Ids.next('src')}', s = comp.height / 1080;
    exec({
      'op': 'add_layer', 'type': 'text', 'id': id, 'name': 'SOURCE', 'text': text, 'font': 'Oswald', 'font_weight': 500, 'font_size': 25 * s,
      'text_color': '#EFE6D2', 'align': right ? 'right' : 'left', 'start': start, 'duration': dur, 'shadow': true,
      'position': [right ? comp.width - 48 * s : 48 * s, top ? 46 * s : comp.height - 46 * s, 0],
    });
    // Put the edge of the words, not their middle, on the margin.
    final l = comp.layerById(id)!;
    l.prop(Props.anchor).staticValue = [right ? l.width : 0, l.height / 2, 0];
    l.prop(Props.opacity).staticValue = [82];
    exec({'op': 'animate_in', 'layer': id, 'preset': 'fade', 'duration': math.min(0.4, dur / 3)});
    exec({'op': 'animate_out', 'layer': id, 'preset': 'fade', 'duration': math.min(0.4, dur / 3)});
  }

  static final _sourceRe = RegExp(r'^\s*(source|sources|src|credit|credits|courtesy|photo|footage|image|via)\s*[:–—-]\s*', caseSensitive: false);
  static bool _isSource(String s) => _sourceRe.hasMatch(s);

  /// Every source named in the video (the text layers of all comps in use) and every
  /// credit kept with the pictures and footage, once each, in the order they appear.
  static List<String> credits(Project p) {
    final out = <String>[];
    final seen = <String>{};
    void add(String s) {
      final t = s.replaceFirst(_sourceRe, '').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (t.length < 3 || t.toLowerCase() == 'your source name') return;
      if (seen.add(t.toLowerCase())) out.add(t);
    }

    void media(Layer l) {
      final d = l.mediaId == null ? '' : p.media[l.mediaId]?.description ?? '';
      if (RegExp(r'https?://|licen[cs]e|public domain|\bCC[ -]?(BY|0)|courtesy|archive\.org|archives\.gov|pexels|pixabay|wikimedia', caseSensitive: false).hasMatch(d)) add(d);
    }

    final done = <String>{};
    void walk(Composition c) {
      if (!done.add(c.id)) return;
      for (final l in [...c.layers]..sort((a, b) => a.start.compareTo(b.start))) {
        if (!l.visible) continue;
        final t = l.text?.text ?? '';
        if (t.isNotEmpty && (l.name.toUpperCase().startsWith('SOURCE') || _isSource(t))) add(t);
        media(l);
        final n = l.type == LayerType.comp ? p.comps[l.compId] : null;
        if (n != null) walk(n);
      }
    }

    walk(p.main);
    return out;
  }

  static void _credits(Project p, Map<String, dynamic> c, CommandResult r, void Function(Map<String, dynamic>) exec) {
    final list = credits(p);
    for (final s in list) {
      r.log.add(s);
    }
    if (list.isEmpty) r.log.add('No sources found: add them with add_source, or fetch_media "source"');
    if (c['add'] != true || list.isEmpty) return;
    final comp = p.editComp, s = comp.height / 1080;
    final start = _num(c, 'start') ?? comp.contentEnd;
    final dur = _num(c, 'duration') ?? math.max(5.0, 3 + list.length * 0.8);
    final id = '${c['id'] ?? Ids.next('credits')}';
    exec({'op': 'add_layer', 'type': 'solid', 'id': '${id}_bg', 'name': 'Credits background', 'color': '#0B0D10', 'start': start, 'duration': dur});
    exec({
      'op': 'add_layer', 'type': 'text', 'id': id, 'name': 'Credits', 'text': '${c['title'] ?? 'Sources'}\n\n${list.join('\n')}', 'font': 'Oswald', 'font_weight': 500,
      'font_size': 34 * s, 'text_color': '#EFE6D2', 'align': 'center', 'start': start, 'duration': dur, 'position': [comp.width / 2, comp.height / 2, 0],
    });
    final h = (list.length + 3) * 34 * s * 1.35;
    if (h > comp.height * 0.8) {
      exec({'op': 'set_keyframe', 'target': id, 'prop': 'position', 'time': start, 'value': [comp.width / 2, comp.height + h / 2, 0], 'ease': 'linear'});
      exec({'op': 'set_keyframe', 'target': id, 'prop': 'position', 'time': start + dur, 'value': [comp.width / 2, -h / 2, 0]});
    } else {
      exec({'op': 'animate_in', 'layer': id, 'preset': 'fade', 'duration': 0.6});
    }
    if (comp.duration < start + dur) comp.duration = start + dur;
  }
}

/// "My look": the user's tint, light and lettering, put on a scene in one click.
class MyLook {
  static const Map<String, dynamic> standard = {
    'background': [
      {'effect': 'blur', 'params': {'amount': 12}},
      {'effect': 'color', 'params': {'brightness': 8, 'contrast': 6, 'saturation': -20}},
      {'effect': 'duotone', 'params': {'dark': '#0B1A27', 'light': '#86C2DE', 'amount': 90}},
    ],
    'hero': [
      {'effect': 'aura', 'params': {'color': '#D86A12', 'amount': 60}},
    ],
    'text': {'font': 'Playfair Display', 'font_weight': 900, 'text_color': '#EFE6D2'},
  };

  /// What the user saved over it (loaded by the app).
  static Map<String, dynamic>? saved;

  static const _keep = {'chroma_key', 'contact_shadow'};

  static bool _covers(Composition comp, Layer l) {
    final s = l.prop(Props.scale).staticValue;
    return l.width * s[0].abs() / 100 >= comp.width * 0.9 && l.height * s[1].abs() / 100 >= comp.height * 0.85;
  }

  static bool _picture(Layer l) => l.visible && !l.adjustment && const {LayerType.image, LayerType.video, LayerType.comp}.contains(l.type);

  /// background | hero | text, or null when the look does not fit the layer.
  static String? roleOf(Composition comp, Layer l) {
    if (l.type == LayerType.text) return 'text';
    if (!_picture(l)) return null;
    final lowest = comp.layers.lastWhere((o) => _picture(o) && _covers(comp, o), orElse: () => l);
    return lowest == l && _covers(comp, l) ? 'background' : 'hero';
  }

  /// The effects of [l] as a part of a look.
  static List<Map<String, dynamic>> effectsOf(Layer l) => [
        for (final e in l.effects)
          if (e.enabled && !_keep.contains(e.type)) {'effect': e.type, 'params': {for (final p in e.params.entries) p.key: List.of(p.value.staticValue)}},
      ];

  /// Changes part of [base] to how [layers] look now (background, hero, text by their role).
  static Map<String, dynamic> learn(Composition comp, Iterable<Layer> layers, [Map<String, dynamic> base = standard]) {
    final out = Map<String, dynamic>.of(base);
    for (final l in layers) {
      final role = roleOf(comp, l);
      if (role == 'text') {
        final t = l.text!;
        out['text'] = {'font': t.fontFamily, 'font_weight': t.fontWeight, 'text_color': '#${(t.color & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}'};
      } else if (role != null) {
        final fx = effectsOf(l);
        if (fx.isNotEmpty) out[role] = fx;
      }
    }
    return out;
  }

  static void apply(Project p, Map<String, dynamic> c, CommandResult r, void Function(Map<String, dynamic>) exec) {
    final comp = p.editComp;
    final look = {...standard, ...?saved, if (c['look'] is Map) ...Map<String, dynamic>.from(c['look'] as Map)};
    final work = <(Layer, String)>[];
    if (c['scene'] == true) {
      final pics = [for (final l in comp.layers) if (_picture(l)) l];
      final bg = pics.where((l) => roleOf(comp, l) == 'background').firstOrNull;
      if (bg != null) work.add((bg, 'background'));
      final heroes = [for (final l in pics) if (l != bg && !_covers(comp, l)) l]
        ..sort((a, b) => (b.width * b.height * b.prop(Props.scale).staticValue[0].abs()).compareTo(a.width * a.height * a.prop(Props.scale).staticValue[0].abs()));
      if (heroes.isNotEmpty) work.add((heroes.first, 'hero'));
      work.addAll([for (final l in comp.layers) if (l.type == LayerType.text && !l.name.toUpperCase().startsWith('SOURCE')) (l, 'text')]);
    } else {
      final want = '${c['role'] ?? 'auto'}';
      for (final id in Win60Commands._ids(c)) {
        final l = Win60Commands._layer(comp, id);
        final role = want == 'auto' ? roleOf(comp, l) : want;
        if (role != null) work.add((l, role));
      }
    }
    if (work.isEmpty) throw CommandError('my_look found nothing to change: name "layers", or pass scene: true inside a scene');
    for (final (l, role) in work) {
      final part = look[role];
      if (role == 'text') {
        if (c['remove'] != true && part is Map && l.type == LayerType.text) exec({'op': 'update_layer', 'layer': l.id, ...Map<String, dynamic>.from(part)});
        continue;
      }
      if (part is! List) continue;
      for (final e in part) {
        if (e is! Map) continue;
        l.effects.removeWhere((x) => x.type == e['effect']);
        if (c['remove'] != true) exec({'op': 'add_effect', 'layer': l.id, 'effect': e['effect'], 'params': e['params'] ?? const {}});
      }
    }
    r.log.add('My look on ${work.map((w) => '${w.$1.name} (${w.$2})').join(', ')}');
  }
}
