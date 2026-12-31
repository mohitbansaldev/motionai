import 'dart:convert';
import 'dart:math' as math;

import '../commands/edit_commands.dart';
import '../engine/anim_links.dart';
import '../engine/precomp.dart';
import '../model/layer.dart';
import '../model/project.dart';
import 'templates.dart';

/// win-60: templates that are whole finished scenes (nested comps, pictures,
/// sounds), made from a part of a project, and everything in them that is
/// called "REPLACE …" as a field to fill in.
class ScenePack {
  static final _replace = RegExp(r'^\s*REPLACE\b[\s:·-]*', caseSensitive: false);
  static final _replaceIn = RegExp(r'\(\s*REPLACE\b[^)]*\)', caseSensitive: false);

  /// One template per comp marker of [p]'s main comp (a part runs to the next marker).
  static List<SceneTemplate> fromMarkers(Project p, {String category = SceneTemplates.pack}) {
    var ms = [for (final m in p.main.markers) if (m.layerId == null && !RegExp(r'^L\d+$').hasMatch(m.label)) m]..sort((a, b) => a.time.compareTo(b.time));
    // Parts numbered like "T2 Round photos": other markers are notes inside them.
    final numbered = [for (final m in ms) if (RegExp(r'^[A-Z]{1,2}\d+\s').hasMatch(m.label)) m];
    if (numbered.length >= 2) ms = numbered;
    final out = <SceneTemplate>[];
    for (int i = 0; i < ms.length; i++) {
      final end = i + 1 < ms.length ? ms[i + 1].time : p.main.duration;
      if (end - ms[i].time < 0.2) continue;
      final t = fromRange(p, ms[i].time, end, name: ms[i].label, category: category);
      if (t != null) out.add(t);
    }
    return out;
  }

  /// "T5 Cover opens" → "t5" (kept over new versions of the same template).
  static String keyOf(String name) => name.trim().split(RegExp(r'\s+')).first.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// What starts in [from]..[to] on [p]'s main comp as a template; null when nothing does.
  static SceneTemplate? fromRange(Project p, double from, double to, {required String name, String category = SceneTemplates.pack}) {
    final top = [for (final l in p.main.layers) if (l.start >= from - 0.02 && l.start < to - 0.02) l];
    return top.any((l) => l.type != LayerType.audio) ? make(p, top, from, name: name, category: category) : null;
  }

  /// A template from [top], layers of [p]'s main comp; [from] becomes its start.
  static SceneTemplate make(Project p, List<Layer> top, double from, {required String name, String category = SceneTemplates.pack, String? id}) {
    final comps = <String, Composition>{};
    final mediaIds = <String>{};
    void see(Iterable<Layer> ls) {
      for (final l in ls) {
        if (l.mediaId != null) mediaIds.add(l.mediaId!);
        final c = l.type == LayerType.comp ? p.comps[l.compId] : null;
        if (c != null && !comps.containsKey(c.id)) {
          comps[c.id] = c;
          see(c.layers);
        }
      }
    }

    see(top);
    final slots = <TemplateSlot>[];
    final where = <String, List<String>>{};
    void slot(String key, TemplateSlot Function(String key) make, String target) {
      if (!where.containsKey(key)) slots.add(make(key));
      where.putIfAbsent(key, () => []).add(target);
    }

    String nice(String s) {
      final t = s.replaceFirst(_replace, '').replaceAll(RegExp(r'\s*\([A-Z]+\d+[a-z]?\)\s*$'), '').trim();
      return t.isEmpty ? s : t[0].toUpperCase() + t.substring(1);
    }

    void fields(Composition c, bool open, String about) {
      // Where some layers say REPLACE, the others (paper, frame, shadow) are not fields.
      final all = open && !c.layers.any((l) => _replace.hasMatch(l.name));
      for (final l in c.layers) {
        final named = _replace.hasMatch(l.name) || all;
        final label = about.isNotEmpty && !_replace.hasMatch(l.name) ? about : nice(l.name);
        final target = '${c.id}/${l.id}';
        if (l.type == LayerType.text && named && (l.text?.text.trim().isNotEmpty ?? false)) {
          final txt = l.text!.text;
          slot('text:$txt', (k) => TemplateSlot(k, 'Text: ${txt.replaceAll('\n', ' ')}', initial: txt), target);
        } else if ((l.type == LayerType.image || l.type == LayerType.video) && named && l.mediaId != null) {
          // The same picture in several places (its light, its shadow) is one field.
          slot('media:${l.mediaId}', (k) => TemplateSlot(k, label, kind: 'media', initial: l.mediaId, media: 'any', max: 1), target);
        }
      }
    }

    // Layers of the template itself that are not a comp: every text and picture.
    for (final l in top) {
      if (l.type == LayerType.text || l.type == LayerType.image || l.type == LayerType.video) fields(Composition(id: '', name: '', width: 1, height: 1, layers: [l]), true, '');
    }
    for (final c in comps.values) {
      final open = _replace.hasMatch(c.name) || _replaceIn.hasMatch(c.name);
      fields(c, open, open ? nice(c.name.replaceAll(_replaceIn, '').trim()) : '');
    }
    // Copies of a replaced picture that are not named (rim light, shadow) follow it.
    for (final c in comps.values) {
      for (final l in c.layers) {
        final key = 'media:${l.mediaId}', target = '${c.id}/${l.id}';
        if (where.containsKey(key) && !where[key]!.contains(target)) where[key]!.add(target);
      }
    }
    // Short keys, media first.
    final ordered = [...slots.where((s) => s.isMedia), ...slots.where((s) => !s.isMedia)];
    final outSlots = <TemplateSlot>[];
    final outWhere = <String, List<String>>{};
    var np = 0, nt = 0;
    for (final s in ordered) {
      final key = s.isMedia ? 'photo_${++np}' : 'text_${++nt}';
      outSlots.add(TemplateSlot(key, s.label, kind: s.kind, initial: s.initial, media: s.media, max: s.max));
      outWhere[key] = where[s.key]!;
    }
    final length = top.where((l) => l.type != LayerType.audio).fold(0.0, (m, l) => math.max(m, l.end)) - from;
    final sounds = top.where((l) => l.type == LayerType.audio).length;
    return SceneTemplate(
      id: id ?? 'pack_${keyOf(name)}', name: name.replaceFirst(RegExp(r'^[A-Z]{1,2}\d+\s+'), '').replaceFirst(RegExp(r'\s*\(sample\)\s*$', caseSensitive: false), ''), category: category,
      subtitle: '${length.toStringAsFixed(0)} s · $np photo${np == 1 ? '' : 's'} and $nt text${nt == 1 ? '' : 's'} to change · $sounds sounds',
      duration: length, previewTime: length * 0.55, slots: outSlots, slotLayers: outWhere,
      layers: [for (final l in top) (l.copy()..moveTo(l.start - from)).toJson()],
      comps: [for (final c in comps.values) c.toJson()],
      media: [for (final id in mediaIds) if (p.media[id] != null) p.media[id]!.toJson()],
      width: p.main.width, height: p.main.height, created: DateTime.now(),
    );
  }

  /// Puts [t] at [start]. Its media must be in [p] under the ids named in
  /// "asset" (LibUi.resolveTemplate imports them), or under their own ids.
  static CommandResult insert(Project p, SceneTemplate t, double start, Map<String, dynamic> values) {
    final pre = Ids.next('s');
    String cid(Object? id) => '${pre}_$id';
    final known = {for (final c in t.comps) '${c['id']}'};
    final mediaOf = <String, String>{};
    for (final m in t.media) {
      final own = '${m['id']}', asset = '${m['asset'] ?? own}';
      final id = p.media.containsKey(asset) ? asset : (p.media.containsKey(own) ? own : null);
      if (id == null) throw CommandError('"${m['name'] ?? own}" of template "${t.name}" is not in this project');
      mediaOf[own] = id;
    }
    Map<String, dynamic> fix(Map<String, dynamic> src, {String? prefix}) {
      final j = jsonDecode(jsonEncode(src)) as Map<String, dynamic>;
      if (known.contains(j['compId'])) j['compId'] = cid(j['compId']);
      if (mediaOf[j['mediaId']] != null) j['mediaId'] = mediaOf[j['mediaId']];
      if (prefix != null) {
        j['id'] = '${prefix}_${j['id']}';
        if (j['parentId'] != null) j['parentId'] = '${prefix}_${j['parentId']}';
        if (j['matte'] is Map) (j['matte'] as Map)['layer'] = '${prefix}_${(j['matte'] as Map)['layer']}';
      }
      return j;
    }

    // Layers keep their ids inside the comps, so links and expressions stay right.
    for (final src in t.comps) {
      final c = Composition.fromJson({
        ...src,
        'id': cid(src['id']),
        'layers': [for (final l in src['layers'] as List? ?? const []) fix(Map<String, dynamic>.from(l as Map))],
      })..locked = false;
      p.comps[c.id] = c;
    }
    final comp = p.main;
    final k = math.min(comp.width / math.max(1, t.width), comp.height / math.max(1, t.height));
    final added = <Layer>[];
    for (final src in t.layers) {
      final l = Layer.fromJson(fix(src, prefix: pre));
      l.moveTo(start + l.start);
      if ((k - 1).abs() > 1e-6 && l.type != LayerType.audio && l.parentId == null) {
        final kx = comp.width / t.width, ky = comp.height / t.height;
        final pos = l.prop(Props.position), sc = l.prop(Props.scale);
        List<double> mv(List<double> v) => [v[0] * kx, v[1] * ky, v.length > 2 ? v[2] : 0];
        List<double> sv(List<double> v) => [v[0] * k, v[1] * k, v.length > 2 ? v[2] : 100];
        pos.staticValue = mv(pos.staticValue);
        sc.staticValue = sv(sc.staticValue);
        for (final f in pos.keyframes) {
          f.value = mv(f.value);
        }
        for (final f in sc.keyframes) {
          f.value = sv(f.value);
        }
      }
      added.add(l);
    }
    comp.layers.insertAll(0, added);
    Object? given(TemplateSlot s) {
      final raw = values[s.key], v = raw is List ? (raw.isEmpty ? null : raw.first) : raw;
      return v == s.initial ? null : v;
    }

    // One new photo of a person also stands in for the poses that were left as they were.
    final pose = RegExp(r'\s*pose \d+.*$', caseSensitive: false);
    final persons = <String, Object>{};
    for (final s in t.slots) {
      final v = given(s);
      if (s.isMedia && v != null && pose.hasMatch(s.label)) persons.putIfAbsent(s.label.replaceFirst(pose, ''), () => v);
    }
    for (final s in t.slots) {
      final v = given(s) ?? (s.isMedia && pose.hasMatch(s.label) ? persons[s.label.replaceFirst(pose, '')] : null);
      if (v == null) continue;
      for (final target in t.slotLayers[s.key] ?? const <String>[]) {
        final at = target.split('/');
        final l = at.first.isEmpty ? comp.layerById('${pre}_${at.last}') : p.comps[cid(at.first)]?.layerById(at.last);
        if (l == null) continue;
        if (s.isMedia) {
          final m = p.media['$v'];
          if (m == null) throw CommandError('No media "$v" for "${s.label}"');
          if (l.mediaId != m.id) fill(p, l, m);
        } else {
          l.text?.text = '$v';
        }
      }
    }
    AnimLinks.bindProject(p);
    Precomp.touch();
    final r = CommandResult();
    final end = added.fold(0.0, (m, l) => math.max(m, l.end));
    if (end > comp.duration) comp.duration = end;
    r.createdIds.addAll([for (final l in added) if (l.type != LayerType.audio) l.id, for (final l in added) if (l.type == LayerType.audio) l.id]);
    r.log.add('Inserted template ${t.name}');
    return r;
  }

  /// Puts [m] where [l]'s picture is: as large as the old one in the direction
  /// that matters, so a photo of another shape leaves no gap (covers the old
  /// box) and a cut-out person keeps the height.
  static void fill(Project p, Layer l, MediaAsset m) {
    final old = l.mediaId == null ? null : p.media[l.mediaId];
    final cut = (old?.path ?? '').toLowerCase().endsWith('.png') && m.path.toLowerCase().endsWith('.png');
    final w0 = l.width, h0 = l.height;
    if (w0 > 0 && h0 > 0 && m.width > 0 && m.height > 0) {
      final k = cut ? h0 / m.height : math.max(w0 / m.width, h0 / m.height);
      List<double> sc(List<double> v) => [v[0] * k, v[1] * k, v.length > 2 ? v[2] : 100];
      final s = l.prop(Props.scale);
      s.staticValue = sc(s.staticValue);
      for (final f in s.keyframes) {
        f.value = sc(f.value);
      }
      // The same point of the picture stays put: its middle, or its foot for a cut-out.
      final a = l.prop(Props.anchor);
      List<double> an(List<double> v) =>
          [m.width / 2 + (v[0] - w0 / 2) / k, cut ? m.height - (h0 - v[1]) / k : m.height / 2 + (v[1] - h0 / 2) / k, v.length > 2 ? v[2] : 0];
      a.staticValue = an(a.staticValue);
      for (final f in a.keyframes) {
        f.value = an(f.value);
      }
    }
    l.mediaId = m.id;
    l.width = m.width;
    l.height = m.height;
    if (l.type == LayerType.video && m.type == MediaType.image) l.type = LayerType.image;
    if (l.type == LayerType.image && m.type == MediaType.video) l.type = LayerType.video;
  }
}
