part of 'components.dart';

// v4-text >>> text components.
// ring_text: text set around a circle (logo rings, seals, badges). Built like
// path_text (one text layer per letter, turned to the tangent), but on a
// circle, per letter CLUSTER (Devanagari conjuncts stay whole) and inside a
// group that can spin.

const _textTypes = ['ring_text'];

const _textLabels = {'ring_text': 'Ring Text (logo ring)'};

/// Commands for the v4 text components (null = not one of them).
List<Map<String, dynamic>>? _textBuild(Project p, Map<String, dynamic> c, _B b) {
  switch ('${c['type']}') {
    case 'ring_text':
      return _TextKit.ringText(b);
  }
  return null;
}

class _TextKit {
  /// Most letters one ring carries (each letter is a layer).
  static const maxLetters = 120;

  /// Rough advance of one letter cluster, in font sizes.
  static double advance(String cluster, double spacing) {
    final cls = TextClusters.classOf(cluster);
    if (cls == ClusterClass.space) return 0.38;
    if (cls == ClusterClass.lower) return 0.58 + spacing;
    if (cls == ClusterClass.other) return 0.55 + spacing;
    if (cls == ClusterClass.devanagari) {
      var consonants = 0;
      for (final cp in cluster.runes) {
        if (cp >= 0x0915 && cp <= 0x0939) consonants++;
      }
      return 0.72 + 0.22 * math.max(0, consonants - 1) + spacing;
    }
    return 0.72 + spacing; // upper case, digits
  }

  /// ring_text {text, radius, x, y, size, color, spin, start_angle, draw, arc, flip, spacing, font, weight, border}
  static List<Map<String, dynamic>> ringText(_B b) {
    final text = b.str('text', 'YOUR TEXT HERE • YOUR TEXT HERE • ').replaceAll('\n', ' ');
    final letters = TextClusters.split(text).take(maxLetters).toList();
    if (letters.every((s) => s.trim().isEmpty)) throw ArgumentError('ring_text needs "text"');
    final radius = math.max(8.0, b.f('radius', b.h * 0.22, b.h));
    final fs = math.max(4.0, b.f('size', b.h * 0.045, b.h));
    final color = b.str('color', '#FFFFFF');
    final spacing = b.n('spacing', 0.08);
    final flip = b.flag('flip', false);

    // Natural angle (degrees) each letter takes on the circle.
    final natural = [for (final s in letters) advance(s, spacing) * fs / radius * 180 / math.pi];
    final total = natural.fold<double>(0, (a, v) => a + v);
    final arcV = b.c['arc'];
    var k = 1.0;
    if (arcV is num && arcV > 0 && total > 0) {
      k = math.min(360.0, arcV.toDouble()) / total;
    } else if (total > 360) {
      k = 360 / total;
    }
    final span = total * k;
    final full = span >= 359.5;
    // Angles are clockwise from the top. Default: the text is centred on the
    // top (flip: on the bottom, reading left to right); a full ring starts at the top.
    final defStart = full ? (flip ? 180.0 : 0.0) : (flip ? 180 + span / 2 : -span / 2);
    final startAngle = b.n('start_angle', defStart);

    final cmds = b.group('Ring Text');
    cmds.addAll(b.nul('ring', 0, 0, name: 'Ring spin'));
    final ring = b.id('ring');

    final drawV = b.c['draw'];
    final draw = drawV == true || (drawV is num && drawV > 0);
    final drawTime = math.min(drawV is num && drawV > 0 ? drawV.toDouble() : 0.9, math.max(0.1, b.dur - 1.0));
    final shown = letters.where((s) => s.trim().isNotEmpty).length;
    final fadeOut = b.c['exit'] != 'none' && b.dur > 1.2;
    final font = b.c['font'];
    final weight = b.n('weight', 800).round();

    var cum = 0.0;
    var n = 0;
    for (int i = 0; i < letters.length; i++) {
      final a = natural[i] * k;
      final ch = letters[i];
      if (ch.trim().isNotEmpty) {
        final mid = cum + a / 2;
        final ang = flip ? startAngle - mid : startAngle + mid;
        final rad = ang * math.pi / 180;
        final id = b.id('ch$n');
        final t0 = draw && shown > 1 ? b.start + drawTime * n / (shown - 1) : b.start;
        cmds.add({
          'op': 'add_layer', 'type': 'text', 'id': id, 'name': 'Ring $ch', 'parent': ring, 'start': t0,
          'duration': math.max(0.1, b.end - t0), 'text': ch, if (font is String) 'font': font, 'font_size': fs,
          'font_weight': weight, 'text_color': color, 'width': fs * 2.4, 'height': fs * 1.6,
          'position': [radius * math.sin(rad), -radius * math.cos(rad), 0], 'shadow': b.flag('shadow', false),
        });
        cmds.add(b.setp(id, 'rotation', [0, 0, flip ? ang + 180 : ang]));
        // Letters fade on (one after another with draw), never pop.
        final fade = draw ? 0.22 : 0.5;
        cmds.add(b.kf(id, 'opacity', t0, 0, 'ease_out'));
        cmds.add(b.kf(id, 'opacity', t0 + fade, 100));
        if (draw) {
          cmds.add(b.kf(id, 'scale', t0, [128, 128, 100], 'ease_out'));
          cmds.add(b.kf(id, 'scale', t0 + fade, [100, 100, 100]));
        }
        if (fadeOut) {
          cmds.add(b.kf(id, 'opacity', b.end - 0.45, 100, 'ease_in'));
          cmds.add(b.kf(id, 'opacity', b.end, 0));
        }
        n++;
      }
      cum += a;
    }

    // Thin circles inside and outside the letters (seal look).
    if (b.flag('border', false)) {
      final sw = math.max(1.0, fs * 0.06);
      for (final (part, r) in [('rim_out', radius + fs * 0.95), ('rim_in', radius - fs * 0.95)]) {
        if (r <= 2) continue;
        cmds.add(b.shape(part, 'ellipse', r * 2, r * 2, 0, 0, fill: 'none', stroke: color, strokeWidth: sw));
        cmds.add(b.kf(b.id(part), 'opacity', b.start, 0, 'ease_out'));
        cmds.add(b.kf(b.id(part), 'opacity', b.start + 0.6, 100));
        if (fadeOut) {
          cmds.add(b.kf(b.id(part), 'opacity', b.end - 0.45, 100, 'ease_in'));
          cmds.add(b.kf(b.id(part), 'opacity', b.end, 0));
        }
      }
    }

    // spin: degrees per second (+ clockwise), steady for the whole life.
    final spin = b.n('spin', 0);
    if (spin != 0) {
      cmds.add(b.kf(ring, 'rotation', b.start, [0, 0, 0], 'linear'));
      cmds.add(b.kf(ring, 'rotation', b.end, [0, 0, spin * b.dur], 'linear'));
    }
    return b.finish(cmds, enter: null, exit: null);
  }
}
// <<< v4-text
