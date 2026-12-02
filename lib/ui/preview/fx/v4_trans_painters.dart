import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../core/engine/fx_math.dart';
import '../../../core/model/layer.dart';

// v4-trans: renderers for the transition effects of the v4-trans batch
// (lib/core/model/effects_catalog.dart, v4-trans block): brush_reveal,
// shape_reveal, cloud_bank. Pure functions of the effect params and the time,
// so the preview and the export match.

/// The v4-trans effect [e] around [child] ([l]'s content box), or null when
/// [e] is not one of them.
Widget? v4TransEffect(Effect e, Widget child, Layer l, double time, {required bool draft, required bool playing}) {
  double p(String k, [int i = 0]) {
    final ap = e.params[k];
    if (ap == null) return 0;
    final v = ap.valueAt(time);
    return i < v.length ? v[i] : v[0];
  }

  Color rgb(String k) =>
      Color.fromARGB(255, p(k, 0).round().clamp(0, 255), p(k, 1).round().clamp(0, 255), p(k, 2).round().clamp(0, 255));
  final seed = stableHash(e.id) & 0xFFFF;

  switch (e.type) {
    case 'brush_reveal':
      final pr = (p('progress') / 100).clamp(0.0, 1.0);
      if (pr >= 0.999) return child;
      if (pr <= 0.001) return Opacity(opacity: 0, child: child);
      return ClipPath(
        clipper: _BrushClipper(pr, p('strokes').round().clamp(2, 6), p('angle'), (p('roughness') / 100).clamp(0.0, 1.0), seed),
        child: child,
      );
    case 'shape_reveal':
      final pr = (p('progress') / 100).clamp(0.0, 1.0);
      if (pr >= 0.999) return child;
      if (pr <= 0.001) return Opacity(opacity: 0, child: child);
      final kind = p('kind').round().clamp(0, 1);
      final cx = p('cx') / 100, cy = p('cy') / 100, tail = p('tail');
      final clipped = ClipPath(clipper: _ShapeClipper(pr, kind, cx, cy, tail), child: child);
      final rim = p('rim');
      if (rim <= 0.01) return clipped;
      return Stack(clipBehavior: Clip.none, children: [
        clipped,
        Positioned.fill(
          child: IgnorePointer(child: CustomPaint(painter: ShapeRimPainter(pr, kind, cx, cy, tail, rim, rgb('rim_color')))),
        ),
      ]);
    case 'cloud_bank':
      final open = (p('open') / 100).clamp(0.0, 1.0);
      if (open >= 0.999) return child;
      return Stack(clipBehavior: Clip.none, children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: CloudBankPainter(open, p('axis').round().clamp(0, 1), p('density'), rgb('color'), rgb('shade'), seed,
                  cheap: draft && playing),
            ),
          ),
        ),
      ]);
    default:
      return null;
  }
}

double _smooth(double x) {
  final t = x.clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

Path _union(Path a, Path b) {
  try {
    return Path.combine(ui.PathOperation.union, a, b);
  } catch (_) {
    return a..addPath(b, Offset.zero);
  }
}

// ------------------------------------------------------------ brush reveal

/// 2-6 overlapping painterly brush strokes (rough, dry edges; bristle
/// streaks behind the head) sweeping across the box in direction [angleDeg]
/// (0 = left → right). Strokes alternate direction like a real brush and
/// start one after another (overlapping). At progress 1 the box is covered.
class BrushReveal {
  static Path path(Size size, double p, int n, double angleDeg, double rough, int seed) {
    final w = size.width, h = size.height;
    final a = angleDeg * math.pi / 180;
    final dir = Offset(math.cos(a), math.sin(a));
    final perp = Offset(-dir.dy, dir.dx);
    final c = Offset(w / 2, h / 2);
    final ext = (w * dir.dx.abs() + h * dir.dy.abs()) / 2; // half length along the strokes
    final across = (w * perp.dx.abs() + h * perp.dy.abs()) / 2; // half length across them
    final band = across * 2 / n;
    final half = band * 0.75; // strokes overlap their neighbours
    final tip = half * 1.3;
    final stag = n <= 1 ? 0.0 : 0.5 / (n - 1);
    final len = 1 - stag * (n - 1);
    final step = math.max(6.0, ext / 18);
    Path? out;
    for (int k = 0; k < n; k++) {
      final q = _smooth((p - k * stag) / len);
      if (q <= 0) continue;
      final fwd = k.isEven;
      final v0 = -across + band * (k + 0.5);
      final s0 = -ext - tip;
      final s1 = ext + tip + half;
      final head = s0 + (s1 - s0) * q;
      final sk = seed + k * 101;
      double edge(double s, int side, int i) {
        final wob = 0.16 * noise1(s / (band * 0.8), sk + side * 7) +
            0.07 * noise1(s / (band * 0.18), sk + side * 13) +
            0.04 * (hash01(sk + side, i) * 2 - 1);
        return half * (1 + rough * wob);
      }

      Offset at(double s, double v) {
        final u = fwd ? s : -s;
        return c + dir * u + perp * v;
      }

      final pts = <Offset>[];
      var i = 0;
      for (double s = s0 - half; s < head; s += step) {
        pts.add(at(s, v0 - edge(s, 0, i++)));
      }
      const capN = 9;
      for (int j = 0; j <= capN; j++) {
        final th = -math.pi / 2 + math.pi * j / capN;
        final r = tip * (0.7 + 0.3 * rough * hash01(sk + 3, j));
        final hv = edge(head, j * 2 < capN ? 0 : 1, 900 + j);
        pts.add(at(head + math.cos(th) * r, v0 + math.sin(th) * hv));
      }
      final back = <Offset>[];
      i = 0;
      for (double s = s0 - half; s < head; s += step) {
        back.add(at(s, v0 + edge(s, 1, i++)));
      }
      pts.addAll(back.reversed);
      var stroke = Path()..addPolygon(pts, true);
      // Dry-brush streaks just behind the head (they thin out as the stroke lands).
      final fade = math.min(1.0, (1 - q) * 4);
      final streaks = Path();
      var any = false;
      for (int j = 0; j < 3; j++) {
        final sw = band * (0.012 + 0.02 * hash01(sk + 41, j)) * rough * fade;
        if (sw < 0.5) continue;
        final sv = v0 + (hash01(sk + 40, j) * 2 - 1) * half * 0.7;
        final sa = head - tip * (1.6 + 1.4 * hash01(sk + 42, j));
        final sb = head - tip * (0.15 + 0.3 * hash01(sk + 43, j));
        streaks.addPolygon([at(sa, sv - sw * 0.3), at(sb, sv - sw), at(sb, sv + sw), at(sa, sv + sw * 0.3)], true);
        any = true;
      }
      if (any) {
        try {
          stroke = Path.combine(ui.PathOperation.difference, stroke, streaks);
        } catch (_) {
          // keep the stroke without streaks
        }
      }
      out = out == null ? stroke : _union(out, stroke);
    }
    return out ?? Path();
  }
}

class _BrushClipper extends CustomClipper<Path> {
  final double progress, angle, rough;
  final int strokes, seed;
  _BrushClipper(this.progress, this.strokes, this.angle, this.rough, this.seed);

  @override
  Path getClip(Size size) => BrushReveal.path(size, progress, strokes, angle, rough, seed);

  @override
  bool shouldReclip(covariant _BrushClipper o) =>
      o.progress != progress || o.strokes != strokes || o.angle != angle || o.rough != rough || o.seed != seed;
}

// ------------------------------------------------------------ shape reveal

/// A circle or speech bubble (oval + curved tail) growing from (cx, cy)
/// (0..1 of the box); at progress 1 it covers the box.
class ShapeReveal {
  static double far(Size s, Offset c) => [Offset.zero, Offset(s.width, 0), Offset(0, s.height), Offset(s.width, s.height)]
      .map((o) => (o - c).distance)
      .reduce(math.max);

  static Path path(Size size, double p, int kind, double cx, double cy, double tailDeg) {
    final c = Offset(cx * size.width, cy * size.height);
    final f = far(size, c);
    if (kind != 1) return Path()..addOval(Rect.fromCircle(center: c, radius: math.max(0.5, f * 1.02 * p)));
    final r = math.max(0.5, f * 1.16 * p);
    final rx = r * 1.1, ry = r * 0.9;
    final body = Path()..addOval(Rect.fromCenter(center: c, width: rx * 2, height: ry * 2));
    final t = tailDeg * math.pi / 180;
    final d = Offset(math.cos(t), math.sin(t));
    final nrm = Offset(-d.dy, d.dx);
    Offset onEdge(double k) => c + Offset(d.dx * rx * k, d.dy * ry * k);
    final base = onEdge(0.7);
    final tip = onEdge(1.5) + nrm * (r * 0.22);
    final bw = r * 0.26;
    final b1 = base + nrm * bw, b2 = base - nrm * bw;
    final q1 = (b1 + tip) / 2 + nrm * (r * 0.06);
    final q2 = (b2 + tip) / 2 + nrm * (r * 0.1);
    final tail = Path()
      ..moveTo(b1.dx, b1.dy)
      ..quadraticBezierTo(q1.dx, q1.dy, tip.dx, tip.dy)
      ..quadraticBezierTo(q2.dx, q2.dy, b2.dx, b2.dy)
      ..close();
    return _union(body, tail);
  }
}

class _ShapeClipper extends CustomClipper<Path> {
  final double progress, cx, cy, tail;
  final int kind;
  _ShapeClipper(this.progress, this.kind, this.cx, this.cy, this.tail);

  @override
  Path getClip(Size size) => ShapeReveal.path(size, progress, kind, cx, cy, tail);

  @override
  bool shouldReclip(covariant _ShapeClipper o) =>
      o.progress != progress || o.kind != kind || o.cx != cx || o.cy != cy || o.tail != tail;
}

/// The rim (border) of the growing shape; fades as the shape leaves the frame.
class ShapeRimPainter extends CustomPainter {
  final double progress, cx, cy, tail, width;
  final int kind;
  final Color color;
  ShapeRimPainter(this.progress, this.kind, this.cx, this.cy, this.tail, this.width, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final a = 1 - _smooth((progress - 0.7) / 0.3);
    if (a <= 0.01) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawPath(
      ShapeReveal.path(size, progress, kind, cx, cy, tail),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeJoin = StrokeJoin.round
        ..color = color.withValues(alpha: a),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ShapeRimPainter o) =>
      o.progress != progress || o.kind != kind || o.cx != cx || o.cy != cy || o.tail != tail || o.width != width || o.color != color;
}

// -------------------------------------------------------------- cloud bank

/// Two banks of soft, shaded cloud puffs meeting in the middle ([open] 0 =
/// closed, full cover) and parting to the sides (axis 0) or top / bottom
/// (axis 1) as [open] goes to 1, growing as they pass the lens.
class CloudBankPainter extends CustomPainter {
  final double open, density;
  final int axis, seed;
  final Color color, shade;
  final bool cheap;
  CloudBankPainter(this.open, this.axis, this.density, this.color, this.shade, this.seed, {this.cheap = false});

  /// Inner edge (along the split axis) of bank [side] (-1 / +1) for a span [len].
  static double innerEdge(double len, double open, double side) {
    final e = open.clamp(0.0, 1.0);
    final travel = len * (0.7 * e + 0.45 * e * e);
    return len / 2 - side * len * 0.16 + side * travel;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || open >= 0.999) return;
    final w = size.width, h = size.height;
    final vertical = axis == 1;
    final len = vertical ? h : w, other = vertical ? w : h;
    Offset pt(double along, double across) => vertical ? Offset(across, along) : Offset(along, across);
    final e = open.clamp(0.0, 1.0);
    final travel = len * (0.7 * e + 0.45 * e * e);
    final big = math.max(w, h);
    final fade = 1 - _smooth((e - 0.75) / 0.25);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // Dense cores: opaque body with a soft inner edge.
    final core = Color.lerp(color, shade, 0.22) ?? color;
    final g = len * 0.14;
    for (final side in const [-1.0, 1.0]) {
      final inner = innerEdge(len, e, side);
      final rect = Rect.fromPoints(pt(inner, -other), pt(inner + side * len * 3, other * 2));
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(pt(inner + side * g, 0), pt(inner, 0),
              [core.withValues(alpha: fade), core.withValues(alpha: 0)]),
      );
    }
    // Puffs: lumpy edges and volume (shaded underside, bright top).
    final count = cheap ? 28 : (36 + density.clamp(0.0, 100.0) * 0.9).round();
    for (int i = 0; i < count; i++) {
      final side = i.isEven ? -1.0 : 1.0;
      final h1 = hash01(seed, i * 7 + 1), h2 = hash01(seed, i * 7 + 2), h3 = hash01(seed, i * 7 + 3);
      final h4 = hash01(seed, i * 7 + 4), h5 = hash01(seed, i * 7 + 5);
      final a0 = side < 0 ? len * (-0.15 + 0.78 * h1) : len * (0.37 + 0.78 * h1);
      final across = other * (-0.1 + 1.2 * h2);
      final along = a0 + side * travel * (0.85 + 0.35 * h4);
      final drift = (h5 - 0.5) * other * 0.18 * e;
      final r = big * (0.07 + 0.12 * h3) * (1 + 0.55 * e);
      final c0 = pt(along, across + drift);
      final sc = c0 + Offset(0, r * 0.24);
      canvas.drawCircle(
        sc,
        r,
        Paint()..shader = ui.Gradient.radial(sc, r, [shade.withValues(alpha: 0.5 * fade), shade.withValues(alpha: 0)]),
      );
      final hc = c0 - Offset(0, r * 0.08);
      canvas.drawCircle(
        hc,
        r,
        Paint()
          ..shader = ui.Gradient.radial(hc, r,
              [color.withValues(alpha: 0.95 * fade), color.withValues(alpha: 0.75 * fade), color.withValues(alpha: 0)], const [0, 0.5, 1]),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CloudBankPainter o) =>
      o.open != open || o.axis != axis || o.density != density || o.color != color || o.shade != shade || o.seed != seed || o.cheap != cheap;
}
