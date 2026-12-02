// v4-text: After Effects / Alight Motion grade text.
//
//   text_animator {layer, id?, by?: char|word|line, props: {opacity?, offset?: [x, y], scale?, rotation?, blur?,
//                  tracking?, color?}, start?, duration?, stagger?, order?: forward|reverse|center|random,
//                  ease?, mode?: in|out|loop, seed?, replace?}
//       adds a range animator to a text layer (or replaces the one with the same id): `props` is the
//       state the units come FROM (in), go TO (out) or swing to and back (loop), unit by unit.
//   remove_text_animator {layer, id?}   — one animator, or all of them without id.
//   ring_text {…}                       — same as add_component {type: "ring_text"}.
//
// Text keys on add_layer / update_layer: text_animators: [ {by, props, …}, … ] | "none" (replaces the
// whole list) and counter: {…, format: indian|lakh|crore|indian_short}.

import 'dart:math' as math;

import '../engine/fx_math.dart' show stableHash;
import '../engine/text_v4.dart';
import '../model/easing.dart';
import '../model/layer.dart';
import '../model/project.dart';
import '../model/text_range.dart';
import 'edit_commands.dart' show CommandError, CommandResult;

typedef TextExec = void Function(Map<String, dynamic> cmd);
typedef TextColor = int Function(dynamic value);

class TextCommands {
  TextCommands._();

  /// Ops that are the same as add_component with that type.
  static const componentOps = ['ring_text'];
  static const ops = ['text_animator', 'remove_text_animator', ...componentOps];

  /// Most range animators one text layer can carry.
  static const maxAnimators = 8;

  static void run(Project p, Map<String, dynamic> c, double now, CommandResult r, TextColor color, TextExec exec) {
    final op = '${c['op']}';
    if (componentOps.contains(op)) {
      exec({...c, 'op': 'add_component', 'type': op});
      return;
    }
    final l = _textLayer(p.editComp, c['layer']);
    final t = l.text!;
    switch (op) {
      case 'text_animator':
        if (c['replace'] == true) t.rangeAnimators.clear();
        final a = parse(l, t, c, color);
        final at = t.rangeAnimators.indexWhere((x) => x.id == a.id);
        if (at >= 0) {
          t.rangeAnimators[at] = a;
        } else {
          if (t.rangeAnimators.length >= maxAnimators) {
            throw CommandError('Layer "${l.id}" already has $maxAnimators text animators (remove one with remove_text_animator)');
          }
          t.rangeAnimators.add(a);
        }
        r.log.add('Text animator ${a.id} on ${l.name}: by ${a.by}, ${a.mode}, ${a.order}');
        if (TextV4.looks.contains(t.animator)) {
          r.log.add('Note: animator "${t.animator}" draws the text itself, so range animators do not show until animator is "none"');
        } else if (t.marks.isNotEmpty || t.extrude > 0) {
          r.log.add('Note: range animators do not show on text with marks or extrude');
        }
      case 'remove_text_animator':
        final id = c['id'];
        if (id == null) {
          t.rangeAnimators.clear();
        } else {
          final before = t.rangeAnimators.length;
          t.rangeAnimators.removeWhere((x) => x.id == '$id');
          if (t.rangeAnimators.length == before) {
            throw CommandError(
                'Layer "${l.id}" has no text animator "$id". It has: ${t.rangeAnimators.isEmpty ? 'none' : t.rangeAnimators.map((x) => x.id).join(', ')}');
          }
        }
        r.log.add('Removed text animator${id == null ? 's' : ' $id'} from ${l.name}');
      default:
        throw CommandError('Unknown text op "$op"');
    }
  }

  /// Text keys of add_layer / update_layer (called at the end of the text keys).
  static void applyText(Layer l, TextData t, Map<String, dynamic> c, TextColor color) {
    final list = c['text_animators'];
    if (list == 'none' || list == false) {
      t.rangeAnimators.clear();
    } else if (list != null) {
      if (list is! List) throw CommandError('"text_animators" must be a list of {by, props, …} or "none"');
      if (list.length > maxAnimators) throw CommandError('"text_animators": at most $maxAnimators per layer');
      t.rangeAnimators.clear();
      for (final e in list) {
        if (e is! Map) throw CommandError('"text_animators" items must be objects like {by: "word", props: {opacity: 0}}');
        final a = parse(l, t, Map<String, dynamic>.from(e), color);
        if (t.rangeAnimators.any((x) => x.id == a.id)) throw CommandError('"text_animators": two animators share the id "${a.id}"');
        t.rangeAnimators.add(a);
      }
    }
    final cm = c['counter'];
    final counter = t.counter;
    if (cm is Map && counter != null && cm['format'] != null) {
      final f = '${cm['format']}'.toLowerCase();
      if (f == 'none' || f.isEmpty) {
        counter.format = '';
      } else if (CounterFormat.all.contains(f)) {
        counter.format = f;
      } else {
        throw CommandError('Unknown counter format "$f". Available: ${CounterFormat.all.join(', ')} (or "none")');
      }
    }
  }

  static Layer _textLayer(Composition comp, dynamic id) {
    if (id is! String) throw CommandError('Missing "layer" (a text layer id)');
    final l = comp.layerById(id);
    if (l == null) throw CommandError('No layer "$id"');
    if (l.text == null) throw CommandError('Layer "$id" is not a text layer');
    return l;
  }

  static double? _num(Map<String, dynamic> c, String k) {
    final v = c[k];
    if (v == null) return null;
    if (v is num) return v.toDouble();
    throw CommandError('"$k" must be a number');
  }

  static String _by(dynamic v) {
    if (v == null) return 'char';
    var s = '$v'.toLowerCase();
    if (s.endsWith('s')) s = s.substring(0, s.length - 1);
    if (s == 'character' || s == 'letter') s = 'char';
    if (!TextRangeAnimator.bys.contains(s)) {
      throw CommandError('"by" must be one of ${TextRangeAnimator.bys.join(', ')} (got "$v")');
    }
    return s;
  }

  static String _oneOf(dynamic v, String key, List<String> allowed, String def) {
    if (v == null) return def;
    final s = '$v'.toLowerCase();
    if (!allowed.contains(s)) throw CommandError('"$key" must be one of ${allowed.join(', ')} (got "$v")');
    return s;
  }

  /// One range animator from a `text_animator` command / `text_animators` item.
  static TextRangeAnimator parse(Layer l, TextData t, Map<String, dynamic> c, TextColor color) {
    final by = _by(c['by']);
    final mode = _oneOf(c['mode'], 'mode', TextRangeAnimator.modes, 'in');
    final order = _oneOf(c['order'], 'order', TextRangeAnimator.orders, 'forward');
    final ease = c['ease'] == null ? (mode == 'out' ? 'ease_in' : 'ease_out') : '${c['ease']}';
    try {
      Easing.parse(ease);
    } on FormatException catch (e) {
      throw CommandError(e.message);
    }
    final pm = c['props'];
    if (pm is! Map || pm.isEmpty) {
      throw CommandError('text_animator needs "props": {${TextRangeAnimator.propKeys.join(', ')}} (the state the letters come from)');
    }
    final props = Map<String, dynamic>.from(pm);
    for (final k in props.keys) {
      if (!TextRangeAnimator.propKeys.contains(k)) {
        throw CommandError('Unknown text animator prop "$k". Available: ${TextRangeAnimator.propKeys.join(', ')}');
      }
    }
    var dx = 0.0, dy = 0.0;
    final off = props['offset'];
    if (off is List && off.length >= 2 && off[0] is num && off[1] is num) {
      dx = (off[0] as num).toDouble();
      dy = (off[1] as num).toDouble();
    } else if (off != null) {
      throw CommandError('props.offset must be [x, y] in px');
    }
    final existing = {for (final a in t.rangeAnimators) a.id};
    var id = c['id'] == null ? '' : '${c['id']}';
    if (id.isEmpty) {
      var k = existing.length + 1;
      while (existing.contains('ta$k')) {
        k++;
      }
      id = 'ta$k';
    }
    final duration = (_num(c, 'duration') ?? (mode == 'loop' ? 1.2 : 0.5)).clamp(0.02, 30.0).toDouble();
    final stagger = (_num(c, 'stagger') ?? (by == 'char' ? 0.04 : (by == 'word' ? 0.12 : 0.25))).clamp(0.0, 10.0).toDouble();
    final seedV = c['seed'];
    if (seedV != null && seedV is! num) throw CommandError('"seed" must be a whole number');
    final a = TextRangeAnimator(
      id: id,
      by: by,
      duration: duration,
      stagger: stagger,
      order: order,
      ease: ease,
      mode: mode,
      seed: seedV is num ? seedV.round() : stableHash('${l.id}/$id'),
      opacity: (_num(props, 'opacity') ?? 100).clamp(0.0, 100.0).toDouble(),
      dx: dx,
      dy: dy,
      scale: (_num(props, 'scale') ?? 100).clamp(0.0, 1000.0).toDouble(),
      rotation: _num(props, 'rotation') ?? 0.0,
      blur: (_num(props, 'blur') ?? 0).clamp(0.0, 200.0).toDouble(),
      tracking: (_num(props, 'tracking') ?? 0).clamp(-200.0, 400.0).toDouble(),
      color: props['color'] == null || props['color'] == 'none' ? 0 : color(props['color']),
    );
    final start = _num(c, 'start');
    if (start != null) {
      a.start = math.max(0.0, start);
    } else if (mode == 'out') {
      // End together with the layer: the last unit finishes on the last frame.
      final n = TextV4.unitCount(t.text, by);
      a.start = math.max(0.0, l.duration - (a.maxRank(n) * stagger + duration));
    }
    return a;
  }
}
