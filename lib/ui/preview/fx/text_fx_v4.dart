import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../core/engine/fx_math.dart' show stableHash;
import '../../../core/engine/text_clusters.dart';
import '../../../core/engine/text_v3.dart';
import '../../../core/engine/text_v4.dart';
import '../../../core/model/layer.dart';
import '../../../core/model/text_range.dart';

/// v4-text: After Effects style text. Draws
///  - range animators (`text_animator`: per letter cluster / word / line
///    opacity, offset, scale, rotation, blur, tracking, colour), and
///  - the animators `outline_fill`, `neon_on`, `glass_word`, `type_cursor`
///    and `blur_in_words`.
class V4TextFx {
  V4TextFx._();

  /// True when the layer can be drawn by [V4TextPainter] (text with marks or
  /// an extruded edge keeps its own painters).
  static bool handles(TextData t) {
    if (t.marks.isNotEmpty || t.extrude > 0) return false;
    return TextV4.animators.contains(t.animator) || t.rangeAnimators.isNotEmpty;
  }

  /// The range animators that play on [shown]: the layer's own, or the one
  /// behind `blur_in_words`. Look animators draw the text themselves.
  static List<TextRangeAnimator> ranges(TextData t, String shown) {
    if (TextV4.looks.contains(t.animator)) return const [];
    if (t.rangeAnimators.isNotEmpty) return t.rangeAnimators;
    if (t.animator == 'blur_in_words') {
      return [TextV4.blurInWords(TextV3.wordRanges(shown).length, t.animDuration, t.fontSize)];
    }
    return const [];
  }

  /// True while one of [list] changes the picture (an upper bound for line
  /// animators: wrapped lines are only known after layout).
  static bool rangesActive(List<TextRangeAnimator> list, String shown, double local) {
    if (list.isEmpty) return false;
    final words = TextV4.unitCount(shown, 'word');
    for (final a in list) {
      final n = a.by == 'char' ? TextV4.unitCount(shown, 'char') : words;
      if (a.activeAt(n, local)) return true;
    }
    return false;
  }

  /// Cache fingerprint of the v4 text keys at [time] (LayerSig).
  static int sig(Layer l, TextData d, double time) {
    if (!handles(d)) return 0;
    final local = time - l.start;
    var h = Object.hashAll([for (final a in d.rangeAnimators) a.signature]);
    if (d.animator == 'type_cursor') {
      h = Object.hash(h, local < d.animDuration ? local : -1.0, TextV4.cursorOn(local, d.animDuration));
    } else if (TextV4.looks.contains(d.animator)) {
      if (local < TextV4.settleTime(d.animator, d.animDuration)) h = Object.hash(h, local);
    } else {
      final shown = d.counter?.valueAt(time) ?? d.text;
      if (rangesActive(ranges(d, shown), shown, local)) h = Object.hash(h, local);
    }
    return h;
  }

  /// The painted text, or null when nothing of v4 shows at [local] (range
  /// animators that have finished: the normal text pipeline draws the layer).
  static Widget? build(Layer l, TextData t, TextStyle style, TextAlign align, String shown, double local, {bool draft = false}) {
    final look = TextV4.looks.contains(t.animator);
    final list = ranges(t, shown);
    if (!look && !rangesActive(list, shown, local)) return null;
    return CustomPaint(
      size: Size(l.width, l.height),
      painter: V4TextPainter(
        text: shown,
        style: style,
        align: align,
        animator: look ? t.animator : 'none',
        local: local,
        duration: t.animDuration,
        ranges: list,
        seed: stableHash(l.id),
        stroke: t.stroke,
        strokeColor: Color(t.strokeColor),
        outline: t.outline,
        cursorColor: t.leadColor == 0 ? null : Color(t.leadColor),
        boxColor: t.boxColor == 0 ? null : Color(t.boxColor),
        draft: draft,
      ),
    );
  }
}

/// One drawn piece of the text with the letter / word / line it belongs to.
class _Unit {
  final String text;
  final Rect box;
  final int ci, wi, li;
  _Unit(this.text, this.box, this.ci, this.wi, this.li);
}

class V4TextPainter extends CustomPainter {
  final String text;
  final TextStyle style;
  final TextAlign align;
  final String animator; // none | outline_fill | neon_on | glass_word | type_cursor
  final double local;
  final double duration;
  final List<TextRangeAnimator> ranges;
  final int seed;
  final double stroke;
  final Color strokeColor;
  final double outline;
  final Color? cursorColor;
  final Color? boxColor;
  final bool draft;

  V4TextPainter({
    required this.text,
    required this.style,
    required this.align,
    required this.animator,
    required this.local,
    required this.duration,
    this.ranges = const [],
    this.seed = 0,
    this.stroke = 0,
    this.strokeColor = const Color(0xFFFFFFFF),
    this.outline = 0,
    this.cursorColor,
    this.boxColor,
    this.draft = false,
  });

  static final LinkedHashMap<String, TextPainter> _cache = LinkedHashMap();

  static const _white = Color(0xFFFFFFFF);
  static const _clear = Color(0x00000000);

  Color get _color => style.color ?? _white;

  String get _styleKey =>
      '${style.fontSize}|${style.fontWeight}|${style.fontFamily}|${style.fontFamilyFallback?.join(',')}|${style.fontStyle}|'
      '${style.letterSpacing}|${style.height}|${style.shadows?.length ?? 0}|$stroke|${strokeColor.toARGB32()}|$outline';

  /// Base style without colour (children carry colour / foreground).
  TextStyle _bare() => TextStyle(
        fontSize: style.fontSize,
        fontWeight: style.fontWeight,
        fontStyle: style.fontStyle,
        fontFamily: style.fontFamily,
        fontFamilyFallback: style.fontFamilyFallback,
        height: style.height,
        letterSpacing: style.letterSpacing,
      );

  /// The layer's shadow at visibility [a] (empty when hidden).
  List<Shadow> _shadows(double a) {
    final s = style.shadows;
    if (s == null || s.isEmpty || a <= 0.001) return const [];
    if (a >= 0.999) return s;
    return [for (final sh in s) Shadow(color: sh.color.withValues(alpha: sh.color.a * a), blurRadius: sh.blurRadius, offset: sh.offset)];
  }

  /// A stroked (hollow) leaf style.
  TextStyle _hollow(Color c, double width, {List<Shadow> shadows = const []}) => TextStyle(
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeJoin = StrokeJoin.round
          ..color = c,
        shadows: shadows,
      );

  /// Leaf style of the layer's normal look in colour [c] (alpha = visibility).
  /// [edge]: the coloured edge pass behind the letters (`stroke`).
  /// [solid]: filled letters even when the layer is outline-only text.
  TextStyle _leaf(Color c, {required bool edge, bool solid = false}) {
    final a = c.a;
    if (edge) return _hollow(strokeColor.withValues(alpha: strokeColor.a * a), stroke * 2, shadows: _shadows(a));
    final shadows = stroke > 0 ? const <Shadow>[] : _shadows(a);
    if (outline > 0 && !solid) return _hollow(c, outline, shadows: shadows);
    return TextStyle(color: c, shadows: shadows);
  }

  TextPainter _layout(List<(String, TextStyle)> runs, double maxWidth) => TextPainter(
        text: TextSpan(style: _bare(), children: [for (final (s, st) in runs) TextSpan(text: s, style: st)]),
        textAlign: align,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxWidth);

  TextPainter _cached(String key, TextPainter Function() make) {
    final hit = _cache.remove(key);
    if (hit != null) return _cache[key] = hit;
    final tp = make();
    _cache[key] = tp;
    while (_cache.length > 400) {
      _cache.remove(_cache.keys.first)?.dispose();
    }
    return tp;
  }

  /// The whole text laid out once in its final colour (positions + resting look).
  TextPainter _static(double maxWidth, {required bool edge, bool solid = false}) => _cached(
      '${edge ? 'E' : (solid ? 'S' : 'F')}|$_styleKey|${_color.toARGB32()}|${align.index}|${maxWidth.round()}|$text',
      () => _layout([(text, _leaf(_color, edge: edge, solid: solid))], maxWidth));

  /// One unit on its own, in colour [c].
  TextPainter _unitPainter(String s, Color c, {required bool edge}) => _cached(
      'u${edge ? 'E' : 'F'}|$_styleKey|${c.toARGB32()}|$s', () => _layout([(s, _leaf(c, edge: edge))], double.infinity));

  /// Paints [tp] once and frees it (layouts that change every frame).
  void _paintOnce(Canvas canvas, TextPainter tp, Offset origin) {
    tp.paint(canvas, origin);
    tp.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (text.isEmpty) return;
    final base = _static(size.width, edge: false, solid: animator == 'outline_fill');
    final dx = switch (align) {
      TextAlign.left => 0.0,
      TextAlign.right => size.width - base.width,
      _ => (size.width - base.width) / 2,
    };
    final origin = Offset(dx, (size.height - base.height) / 2);
    final fs = style.fontSize ?? 48;
    final bc = boxColor;
    if (bc != null) {
      final r = origin & base.size;
      final box = Rect.fromLTRB(r.left - fs * 0.35, r.top - fs * 0.12, r.right + fs * 0.35, r.bottom + fs * 0.12);
      canvas.drawRRect(RRect.fromRectAndRadius(box, Radius.circular(fs * 0.2)), Paint()..color = bc);
    }
    switch (animator) {
      case 'outline_fill':
        _outlineFill(canvas, origin, base, size.width, fs);
        return;
      case 'neon_on':
        _neon(canvas, origin, size.width, fs);
        return;
      case 'glass_word':
        _glass(canvas, origin, base, size.width, fs);
        return;
      case 'type_cursor':
        _typeCursor(canvas, origin, base, size.width, fs);
        return;
    }
    if (ranges.isNotEmpty && _ranged(canvas, origin, base, fs)) return;
    if (stroke > 0) _static(size.width, edge: true).paint(canvas, origin);
    base.paint(canvas, origin);
  }

  // ---------------------------------------------------------- range animators

  Rect? _boxOf(TextPainter base, int a, int b) {
    Rect? box;
    for (final tb in base.getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: b))) {
      final r = tb.toRect();
      box = box == null ? r : box.expandToInclude(r);
    }
    return box;
  }

  /// [a, b) without the white space at its ends.
  (int, int) _trimmed(int a, int b) {
    while (a < b && text.substring(a, a + 1).trim().isEmpty) {
      a++;
    }
    while (b > a && text.substring(b - 1, b).trim().isEmpty) {
      b--;
    }
    return (a, b);
  }

  /// The laid-out lines of the text (wraps included), without empty ones.
  List<(int, int)> _lineRanges(TextPainter base) {
    final out = <(int, int)>[];
    var at = 0;
    var guard = 0;
    while (at < text.length && guard < 2000) {
      guard++;
      final r = base.getLineBoundary(TextPosition(offset: at));
      final end = math.min(text.length, r.end > at ? r.end : at + 1);
      final (a, b) = _trimmed(at, end);
      if (b > a) out.add((a, b));
      at = end;
    }
    return out;
  }

  static int _indexOf(List<(int, int)> ranges, int offset) {
    for (int i = 0; i < ranges.length; i++) {
      if (offset >= ranges[i].$1 && offset < ranges[i].$2) return i;
    }
    return -1;
  }

  /// Draws the text unit by unit. False when there is nothing to animate
  /// (the caller draws the resting text).
  bool _ranged(Canvas canvas, Offset origin, TextPainter base, double fs) {
    final words = TextV3.wordRanges(text);
    final lines = _lineRanges(base);
    final byChar = ranges.any((a) => a.by == 'char');
    final byWord = ranges.any((a) => a.by == 'word');

    // Units at the finest grain any animator asks for.
    final units = <_Unit>[];
    if (byChar) {
      for (final (a, b) in TextClusters.ranges(text)) {
        final s = text.substring(a, b);
        if (s.trim().isEmpty) continue;
        final box = _boxOf(base, a, b);
        if (box == null || box.isEmpty) continue;
        units.add(_Unit(s, box, units.length, _indexOf(words, a), _indexOf(lines, a)));
      }
    } else if (byWord) {
      for (int i = 0; i < words.length; i++) {
        final (a, b) = words[i];
        final box = _boxOf(base, a, b);
        if (box == null || box.isEmpty) continue;
        units.add(_Unit(text.substring(a, b), box, -1, i, _indexOf(lines, a)));
      }
    } else {
      for (int i = 0; i < lines.length; i++) {
        final (a, b) = lines[i];
        final box = _boxOf(base, a, b);
        if (box == null || box.isEmpty) continue;
        units.add(_Unit(text.substring(a, b), box, -1, -1, i));
      }
    }
    if (units.isEmpty) return false;

    // Pivots of the coarser grains (a word animator turns a letter around
    // the middle of its word).
    final wordBoxes = [for (final (a, b) in words) _boxOf(base, a, b)];
    final lineBoxes = [for (final (a, b) in lines) _boxOf(base, a, b)];
    final ranks = [
      for (final a in ranges) a.ranks(a.by == 'char' ? units.length : (a.by == 'word' ? words.length : lines.length)),
    ];
    final midX = origin.dx + base.width / 2;
    final letter = math.max(1.0, fs * 0.6);

    for (final edge in [if (stroke > 0) true, false]) {
      for (final u in units) {
        var alpha = 1.0, blur = 0.0, mix = 0.0;
        var tint = 0;
        var hidden = false;
        canvas.save();
        for (int k = 0; k < ranges.length; k++) {
          final a = ranges[k];
          final idx = a.by == 'char' ? u.ci : (a.by == 'word' ? u.wi : u.li);
          final rk = ranks[k];
          if (idx < 0 || idx >= rk.length) continue;
          final amount = a.amountAt(rk[idx], local);
          if (amount == 0) continue;
          Rect? own;
          if (a.by == 'word' && u.wi >= 0 && u.wi < wordBoxes.length) own = wordBoxes[u.wi];
          if (a.by == 'line' && u.li >= 0 && u.li < lineBoxes.length) own = lineBoxes[u.li];
          final pivot = (own ?? u.box).shift(origin);
          final s = a.state(amount, (pivot.center.dx - midX) / letter);
          alpha *= s.opacity;
          blur += s.blur;
          if (s.color != 0 && s.colorMix >= mix) {
            mix = s.colorMix;
            tint = s.color;
          }
          if (s.scale <= 0.001) hidden = true;
          if (s.dx != 0 || s.dy != 0) canvas.translate(s.dx, s.dy);
          if (!hidden && (s.rotation != 0 || s.scale != 1)) {
            final c = pivot.center;
            canvas.translate(c.dx, c.dy);
            if (s.rotation != 0) canvas.rotate(s.rotation * math.pi / 180);
            if (s.scale != 1) canvas.scale(s.scale);
            canvas.translate(-c.dx, -c.dy);
          }
        }
        if (!hidden && alpha > 0.002) {
          // The tint moves in 32 steps so the per-unit layouts stay cached.
          final c = mix <= 0.002 ? _color : (Color.lerp(_color, Color(tint), (mix * 32).round() / 32) ?? _color);
          final tp = _unitPainter(u.text, c, edge: edge);
          final box = u.box.shift(origin);
          final pos = Offset(box.left + (box.width - tp.width) / 2, box.top + (box.height - tp.height) / 2);
          if (alpha < 0.998 || blur > 0.05) {
            final pad = blur * 3 + stroke * 2 + fs * 0.3;
            final paint = Paint()..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0).toDouble());
            if (blur > 0.05 && !draft) paint.imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal);
            canvas.saveLayer((pos & tp.size).inflate(pad), paint);
            tp.paint(canvas, pos);
            canvas.restore();
          } else {
            tp.paint(canvas, pos);
          }
        }
        canvas.restore();
      }
    }
    return true;
  }

  // ------------------------------------------------------------ outline_fill

  void _outlineFill(Canvas canvas, Offset origin, TextPainter base, double maxWidth, double fs) {
    final width = outline > 0 ? outline : math.max(1.5, fs * 0.035);
    final lineColor = stroke > 0 ? strokeColor : _color;
    final clusters = TextClusters.ranges(text);
    final n = clusters.length;
    final settled = n == 0 || TextV4.outlineLevel(n - 1, n, local, duration) >= 0.999;
    if (settled) {
      _cached('OL|$_styleKey|${lineColor.toARGB32()}|$width|${align.index}|${maxWidth.round()}|$text',
          () => _layout([(text, _hollow(lineColor, width))], maxWidth)).paint(canvas, origin);
    } else {
      // Outlines come on letter by letter; neighbours with the same level share a run.
      final runs = <(String, TextStyle)>[];
      var from = 0;
      var level = -1.0;
      for (int i = 0; i < n; i++) {
        final q = (TextV4.outlineLevel(i, n, local, duration) * 20).round() / 20;
        if (i > 0 && q != level) {
          runs.add((text.substring(from, clusters[i].$1), _hollow(lineColor.withValues(alpha: lineColor.a * level), width)));
          from = clusters[i].$1;
        }
        level = q;
      }
      runs.add((text.substring(from), _hollow(lineColor.withValues(alpha: lineColor.a * math.max(0.0, level)), width)));
      _paintOnce(canvas, _layout(runs, maxWidth), origin);
    }
    final w = TextV4.fillWipe(local, duration);
    if (w <= 0) return;
    if (w >= 1) {
      base.paint(canvas, origin);
      return;
    }
    // The fill wipes in left to right behind a soft edge.
    final r = (origin & base.size).inflate(fs * 0.4);
    final soft = fs * 0.7;
    final x0 = r.left - soft + (r.width + soft) * w;
    canvas.saveLayer(r, Paint());
    base.paint(canvas, origin);
    canvas.drawRect(
        r,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(Offset(x0, 0), Offset(x0 + soft, 0), const [_white, Color(0x00FFFFFF)]));
    canvas.restore();
  }

  // ----------------------------------------------------------------- neon_on

  /// A tube at brightness [level]: unlit glass → hot core with a glow.
  TextStyle _tube(double level, double fs) {
    final l = level.clamp(0.0, 1.0).toDouble();
    final tube = _color;
    final core = (Color.lerp(tube, _white, 0.72 * l) ?? tube).withValues(alpha: tube.a * (0.16 + 0.84 * l));
    final glow = l <= 0.01
        ? const <Shadow>[]
        : [
            Shadow(color: tube.withValues(alpha: tube.a * 0.9 * l), blurRadius: fs * 0.10),
            Shadow(color: tube.withValues(alpha: tube.a * 0.65 * l), blurRadius: fs * 0.32),
            if (!draft) Shadow(color: tube.withValues(alpha: tube.a * 0.4 * l), blurRadius: fs * 0.75),
          ];
    if (outline > 0) return _hollow(core, outline, shadows: glow);
    return TextStyle(color: core, shadows: glow);
  }

  void _neon(Canvas canvas, Offset origin, double maxWidth, double fs) {
    final words = TextV3.wordRanges(text);
    final levels = [for (int i = 0; i < words.length; i++) TextV4.neonLevel(local, duration, TextV4.neonLag(i, seed))];
    final first = levels.isEmpty ? 1.0 : levels.first;
    if (levels.every((v) => v == first)) {
      _cached('NE|$_styleKey|${_color.toARGB32()}|$first|$draft|${align.index}|${maxWidth.round()}|$text',
          () => _layout([(text, _tube(first, fs))], maxWidth)).paint(canvas, origin);
      return;
    }
    // Words strike a little apart (only word gaps split the runs, so letters keep their shaping).
    final runs = <(String, TextStyle)>[];
    var at = 0;
    for (int i = 0; i < words.length; i++) {
      final (a, b) = words[i];
      if (a > at) runs.add((text.substring(at, a), _tube(0, fs)));
      runs.add((text.substring(a, b), _tube(levels[i], fs)));
      at = b;
    }
    if (at < text.length) runs.add((text.substring(at), _tube(0, fs)));
    _paintOnce(canvas, _layout(runs, maxWidth), origin);
  }

  // -------------------------------------------------------------- glass_word

  void _glass(Canvas canvas, Offset origin, TextPainter base, double maxWidth, double fs) {
    final enter = TextV4.glassIn(local, duration);
    if (enter <= 0.002) return;
    final r = (origin & base.size).inflate(fs * 0.5);
    final lineCount = math.max(1, base.computeLineMetrics().length);
    final lineH = base.height / lineCount;
    final tint = _color;
    final key = '$_styleKey|${tint.toARGB32()}|${align.index}|${maxWidth.round()}|${origin.dy.round()}|${lineH.round()}|$text';

    // Body: a vertical gradient per line (bright top, a hard gloss line, deep bottom).
    final body = _cached('GB|$key', () {
      final paint = Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, origin.dy),
          Offset(0, origin.dy + lineH),
          [
            Color.lerp(tint, _white, 0.78) ?? tint,
            Color.lerp(tint, _white, 0.30) ?? tint,
            (Color.lerp(tint, const Color(0xFF000000), 0.22) ?? tint).withValues(alpha: tint.a * 0.86),
            tint.withValues(alpha: tint.a * 0.94),
          ],
          const [0.0, 0.47, 0.5, 1.0],
          TileMode.repeated,
        );
      return _layout([(text, TextStyle(foreground: paint, shadows: _shadows(1)))], maxWidth);
    });
    // Rim: a thin light edge, like the bevel of cut glass.
    final rim = _cached(
        'GR|$key', () => _layout([(text, _hollow(_white.withValues(alpha: 0.55), math.max(1.0, fs * 0.018)))], maxWidth));

    final whole = enter < 0.998;
    if (whole) {
      final c = r.center;
      final sc = 1.06 - 0.06 * enter;
      canvas.saveLayer(r.inflate(fs * 0.3), Paint()..color = Color.fromRGBO(0, 0, 0, enter.clamp(0.0, 1.0).toDouble()));
      canvas.translate(c.dx, c.dy);
      canvas.scale(sc);
      canvas.translate(-c.dx, -c.dy);
    }
    body.paint(canvas, origin);
    rim.paint(canvas, origin);

    // Highlight: a slanted band of light that crosses the letters once.
    final sweep = TextV4.glassSweep(local, duration);
    if (sweep >= 0) {
      final shine = _cached('GS|$key', () => _layout([(text, const TextStyle(color: Color(0xE6FFFFFF), shadows: []))], maxWidth));
      final bw = fs * 0.55;
      final cx = r.left - bw + (r.width + bw * 2) * sweep;
      canvas.saveLayer(r, Paint());
      shine.paint(canvas, origin);
      canvas.drawRect(
          r,
          Paint()
            ..blendMode = BlendMode.dstIn
            ..shader = ui.Gradient.linear(
              Offset(cx - bw, r.top),
              Offset(cx + bw, r.top + bw * 0.6),
              const [Color(0x00FFFFFF), _white, Color(0x00FFFFFF)],
              const [0.0, 0.5, 1.0],
            ));
      canvas.restore();
    }
    if (whole) canvas.restore();
  }

  // ------------------------------------------------------------- type_cursor

  void _typeCursor(Canvas canvas, Offset origin, TextPainter base, double maxWidth, double fs) {
    final n = TextClusters.count(text);
    final shown = TextV4.typedCount(n, local, duration);
    final cut = TextClusters.prefixEnd(text, shown);
    if (shown >= n) {
      if (stroke > 0) _static(maxWidth, edge: true).paint(canvas, origin);
      base.paint(canvas, origin);
    } else {
      // The letters still to come keep their place (transparent), so nothing reflows.
      for (final edge in [if (stroke > 0) true, false]) {
        final runs = <(String, TextStyle)>[];
        if (cut > 0) runs.add((text.substring(0, cut), _leaf(_color, edge: edge)));
        runs.add((text.substring(cut), _leaf(_clear, edge: edge)));
        _paintOnce(canvas, _layout(runs, maxWidth), origin);
      }
    }
    if (!TextV4.cursorOn(local, duration)) return;
    final caret = base.getOffsetForCaret(TextPosition(offset: cut), Rect.zero);
    final lineH = base.preferredLineHeight;
    final block = Rect.fromLTWH(origin.dx + caret.dx + fs * 0.06, origin.dy + caret.dy + lineH * 0.1, fs * 0.5, lineH * 0.8);
    canvas.drawRect(block, Paint()..color = cursorColor ?? _color);
  }

  @override
  bool shouldRepaint(covariant V4TextPainter o) =>
      o.local != local ||
      o.text != text ||
      o.style != style ||
      o.align != align ||
      o.animator != animator ||
      o.duration != duration ||
      o.seed != seed ||
      o.stroke != stroke ||
      o.strokeColor != strokeColor ||
      o.outline != outline ||
      o.cursorColor != cursorColor ||
      o.boxColor != boxColor ||
      o.draft != draft ||
      !_sameRanges(o.ranges, ranges);

  static bool _sameRanges(List<TextRangeAnimator> a, List<TextRangeAnimator> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].signature != b[i].signature) return false;
    }
    return true;
  }
}
