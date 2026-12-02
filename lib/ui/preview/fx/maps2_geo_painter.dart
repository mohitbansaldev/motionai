// v4-maps2: Nitish Rajput-style map extras for the geo layer painter.
//
// Flag fills (clipped to the country, slow cloth shading), painted / relief
// land surfaces, the parchment overlay, big texts lying on the map, 3D pie /
// bar / column charts standing on the map, flowing routes and front lines.
// [GeoPainter] owns the canvas order; this file only draws the pieces.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/geo/geo_projection.dart';
import '../../../core/geo/geo_spec.dart';
import '../../../core/geo/geo_styles.dart';
import '../../../core/presets/flags.dart';
import '../../../core/presets/world_map.dart';
import '../../../fonts/font_catalog.dart';

class Maps2Geo {
  final GeoSpec g;
  final GeoStyle st;
  final GeoView v;
  final double progress; // 0..1
  final double local; // seconds into the layer
  final bool draft;

  const Maps2Geo(this.g, this.st, this.v, this.progress, this.local, this.draft);

  static Color _c(int argb, [double a = 1]) => Color(argb).withValues(alpha: Color(argb).a * a.clamp(0.0, 1.0));

  static double _ease(double x) {
    final t = x.clamp(0.0, 1.0).toDouble();
    return 1 - math.pow(1 - t, 3).toDouble();
  }

  /// Linear 0..1 position of geo_progress inside a reveal window.
  double _raw(double from, double to) {
    if (to <= from) return progress >= from ? 1 : 0;
    return ((progress - from) / (to - from)).clamp(0.0, 1.0).toDouble();
  }

  static double _lum(int argb) => (0.299 * ((argb >> 16) & 0xFF) + 0.587 * ((argb >> 8) & 0xFF) + 0.114 * (argb & 0xFF)) / 255;

  static int _hexStr(String s) {
    var h = s.trim().replaceFirst('#', '');
    if (h.length == 6) h = 'FF$h';
    return int.tryParse(h, radix: 16) ?? 0xFF808080;
  }

  static int _hash(int a, int b) {
    var x = (a * 73856093) ^ (b * 19349663);
    x = (x ^ (x >> 13)) * 1274126177;
    return (x ^ (x >> 16)) & 0x7FFFFFFF;
  }

  // ------------------------------------------------------------ flags

  /// Flag by country name / ISO code (through the world map when the flag
  /// table does not know the spelling), or null.
  static FlagDesign? findFlag(String name) {
    final f = Flags.find(name);
    if (f != null) return f;
    final c = WorldMap.find(name);
    if (c == null) return null;
    return Flags.find(c.a2) ?? Flags.find(c.a3) ?? Flags.find(c.name);
  }

  /// The flag that fills highlight [h] of country [c] (null = plain fill).
  static FlagDesign? flagFor(GeoHighlight h, Country c) {
    if (!h.flag) return null;
    final code = h.flagCode;
    if (code != null) return findFlag(code);
    return Flags.find(c.a2) ?? Flags.find(c.a3) ?? Flags.find(c.name);
  }

  /// Background colour of a flag (islands the flag box does not reach, slab sides).
  static int flagBase(FlagDesign f) => f.parts.isEmpty ? 0xFF808080 : _hexStr(f.parts.first.color);

  /// The box the flag is stretched over: the biggest contour of [p] plus the
  /// contours near it (an archipelago), without far islands and wrap copies.
  Rect flagBox(Path p) {
    final boxes = <Rect>[];
    for (final m in p.computeMetrics()) {
      final b = m.extractPath(0, m.length).getBounds();
      if (b.width > 0 && b.height > 0) boxes.add(b);
    }
    if (boxes.isEmpty) return p.getBounds();
    boxes.sort((a, b) => (b.width * b.height).compareTo(a.width * a.height));
    final ww = v.isGlobe ? 0.0 : v.worldWidth;
    final used = <Rect>[boxes.first];
    var box = boxes.first;
    var sum = box.width * box.height;
    for (int i = 1; i < boxes.length && i < 48; i++) {
      final b = boxes[i];
      // A wrap copy of a contour that is already in.
      if (ww > 0 && used.any((o) => ((b.left - o.left).abs() - ww).abs() < 2 && (b.top - o.top).abs() < 2)) continue;
      final u = box.expandToInclude(b);
      final area = b.width * b.height;
      if (u.width * u.height <= 2 * (sum + area)) {
        box = u;
        sum += area;
        used.add(b);
      }
    }
    return box;
  }

  /// Fills [top] (a country / region face) with [flag]: clipped to the shape,
  /// with a slow cloth shading that travels with [local] and a soft inner shade.
  void paintFlag(Canvas canvas, Path top, FlagDesign flag, double a) {
    if (a <= 0) return;
    final b = flagBox(top);
    if (b.width < 1 || b.height < 1) return;
    final screen = Rect.fromLTWH(0, 0, v.w, v.h);
    final ww = v.isGlobe ? 0.0 : v.worldWidth;
    canvas.save();
    canvas.clipPath(top);
    if (a < 0.999) {
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, a));
    } else {
      canvas.save();
    }
    for (final dx in [0.0, if (ww > 0) ww, if (ww > 0) -ww]) {
      final r = b.shift(Offset(dx, 0));
      if (dx != 0 && !r.overlaps(screen)) continue;
      canvas.save();
      canvas.translate(r.left, r.top);
      canvas.scale(r.width / 100, r.height / 100);
      for (final part in flag.parts) {
        final path = Path();
        for (final ring in part.rings) {
          if (ring.length < 6) continue;
          path.moveTo(ring[0], ring[1]);
          for (int i = 2; i + 1 < ring.length; i += 2) {
            path.lineTo(ring[i], ring[i + 1]);
          }
          path.close();
        }
        canvas.drawPath(path, Paint()..color = Color(_hexStr(part.color)));
      }
      canvas.restore();
      // Cloth: soft light and shade bands drifting across the flag.
      final period = math.max(40.0, r.width * 0.42);
      final o = Offset(r.left + ((local * 0.11) % 1.0) * period, r.top);
      canvas.drawRect(
          r.inflate(4),
          Paint()
            ..shader = ui.Gradient.linear(
                o,
                o.translate(period, period * 0.22),
                const [Color(0x24FFFFFF), Color(0x00FFFFFF), Color(0x2B000000), Color(0x00000000), Color(0x24FFFFFF)],
                const [0.0, 0.25, 0.5, 0.75, 1.0],
                TileMode.repeated));
    }
    canvas.restore(); // layer
    // Painted depth: the colours sink a little towards the border.
    final edge = (b.shortestSide * 0.06).clamp(3.0, 14.0).toDouble();
    canvas.drawPath(
        top,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = edge
          ..color = Color.fromRGBO(0, 0, 0, 0.26 * a)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, edge * 0.5));
    canvas.restore();
  }

  /// Soft burnt / shaded edge inside [p] (painted map styles).
  void innerEdge(Canvas canvas, Path p, int color, double width, double a) {
    if (color >> 24 == 0 || width <= 0 || a <= 0) return;
    canvas.save();
    canvas.clipPath(p);
    canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = _c(color, 0.5 * a)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(0.5, width * 0.45)));
    canvas.restore();
  }

  // ------------------------------------------------------------ land surface

  /// Style land surface over the plain land fill: burnt inner edges and
  /// pigment mottling (parchment), embossed coasts, bumps and hachures (relief).
  void paintLand(Canvas canvas, Path land) {
    final relief = st.texture == 'relief';
    final painted = st.texture == 'parchment';
    final edged = st.landEdge >> 24 != 0 && st.landEdgeWidth > 0;
    if (!relief && !painted && !edged) return;
    canvas.save();
    canvas.clipPath(land);
    if (relief) {
      final dark = _lum(st.land) < 0.4;
      final d = draft ? 3.0 : 4.0;
      // The land rises from the sea, lit from the upper left.
      canvas.drawPath(
          land.shift(Offset(d, d)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = d * 2.2
            ..color = Color.fromRGBO(255, 255, 255, dark ? 0.16 : 0.5)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, d * 0.9));
      canvas.drawPath(
          land.shift(Offset(-d, -d)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = d * 2.2
            ..color = Color.fromRGBO(0, 0, 0, dark ? 0.5 : 0.22)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, d * 0.9));
      _bumps(canvas,
          light: Color.fromRGBO(255, 255, 255, dark ? 0.07 : 0.24), shade: Color.fromRGBO(0, 0, 0, dark ? 0.30 : 0.13), hatch: _c(st.border, 0.4));
    } else if (painted) {
      _bumps(canvas, light: const Color(0x26FFF4D6), shade: _c(st.landEdge == 0 ? 0xFF5A2E10 : st.landEdge, 0.14));
    }
    if (edged) {
      canvas.drawPath(
          land,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = st.landEdgeWidth
            ..color = _c(st.landEdge, 0.5)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, st.landEdgeWidth * 0.45));
    }
    canvas.restore();
  }

  /// Soft light / shade blobs (and short hachures) on a lon / lat grid, so the
  /// "terrain" travels with the map. Finer points fade in as the map zooms in.
  void _bumps(Canvas canvas, {required Color light, required Color shade, Color? hatch}) {
    const rad = math.pi / 180;
    final ppd = v.isGlobe ? v.radius * rad : v.worldWidth / 360; // px per degree near the centre
    if (ppd <= 0) return;
    var step = 6.0;
    while (step * ppd > 90 && step > 0.05) {
      step /= 2;
    }
    // 0 just after the grid got finer, 1 just before it gets finer again.
    final t = ((2 * step * ppd) / 90 - 1).clamp(0.0, 1.0).toDouble();
    double spanLon, spanLat;
    if (v.isGlobe) {
      final half = math.sqrt(v.w * v.w + v.h * v.h) / 2;
      final ang = math.asin(math.min(1.0, half / math.max(1.0, v.radius))) / rad + 2 * step;
      spanLon = math.min(180.0, ang / math.max(0.2, math.cos(v.lat0 * rad).abs()));
      spanLat = math.min(90.0, ang);
    } else {
      spanLon = math.min(180.0, v.w / 2 / ppd + 2 * step);
      spanLat = math.min(90.0, v.h / 2 / ppd * 1.15 + 2 * step);
    }
    final i0 = ((v.lon0 - spanLon) / step).floor(), i1 = ((v.lon0 + spanLon) / step).ceil();
    final j0 = (math.max(-84.0, v.lat0 - spanLat) / step).floor(), j1 = (math.min(84.0, v.lat0 + spanLat) / step).ceil();
    final rBase = step * ppd * 0.55 * (2 - t), rFine = step * ppd * 0.55;
    final lightB = Path(), shadeB = Path(), lightF = Path(), shadeF = Path(), hatchB = Path(), hatchF = Path();
    for (int j = j0; j <= j1; j++) {
      final lat = j * step;
      if (lat.abs() > 84) continue;
      for (int i = i0; i < i1; i++) {
        final lon = i * step;
        final lw = ((lon + 180) % 360) - 180;
        final hsh = _hash((lw * 1000).round(), (lat * 1000).round());
        if (hsh % 100 < 38) continue; // irregular terrain: leave gaps
        final fine = i.isOdd || j.isOdd; // not on the coarser (2 × step) grid
        if (fine && t <= 0.01) continue;
        // Jitter by the grid the point first appeared on, so it never jumps.
        var own = step;
        var ii = i, jj = j;
        while (ii.isEven && jj.isEven && own < 6) {
          ii ~/= 2;
          jj ~/= 2;
          own *= 2;
        }
        final jx = ((hsh >> 8) % 1000) / 1000 - 0.5, jy = ((hsh >> 18) % 1000) / 1000 - 0.5;
        final (x, y, vis) = v.project(lon + jx * own * 0.8, lat + jy * own * 0.8);
        if (!vis) continue;
        final rr = (fine ? rFine : rBase) * (0.6 + 0.8 * ((hsh >> 4) % 100) / 100);
        if (x < -2 * rr || y < -2 * rr || x > v.w + 2 * rr || y > v.h + 2 * rr) continue;
        final k = rr * 0.28;
        (fine ? lightF : lightB).addOval(Rect.fromCenter(center: Offset(x - k, y - k), width: rr * 2.2, height: rr * 1.3));
        (fine ? shadeF : shadeB).addOval(Rect.fromCenter(center: Offset(x + k, y + k), width: rr * 2.2, height: rr * 1.3));
        if (hatch != null && (hsh >> 3) % 3 == 0) {
          final hp = fine ? hatchF : hatchB;
          final l = rr * 0.3;
          for (int q = 0; q < 3; q++) {
            final sx = x + rr * (0.2 + q * 0.2), sy = y + rr * (0.15 + q * 0.12);
            hp.moveTo(sx + l, sy - l);
            hp.lineTo(sx - l, sy + l);
          }
        }
      }
    }
    void blob(Path p, Color c, double mul, double r) {
      if (mul <= 0) return;
      canvas.drawPath(
          p,
          Paint()
            ..color = c.withValues(alpha: c.a * mul)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(0.5, r * 0.45)));
    }

    blob(shadeB, shade, 1, rBase);
    blob(lightB, light, 1, rBase);
    blob(shadeF, shade, t, rFine);
    blob(lightF, light, t, rFine);
    final hc = hatch;
    if (hc != null) {
      final hatchPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round
        ..color = hc;
      canvas.drawPath(hatchB, hatchPaint);
      if (t > 0) {
        hatchPaint.color = hc.withValues(alpha: hc.a * t);
        canvas.drawPath(hatchF, hatchPaint);
      }
    }
  }

  /// Aged paper over the whole map: stains, fibres, grain and burnt edges.
  void paintParchment(Canvas canvas, Size size) {
    final rnd = math.Random(11);
    final w = size.width, h = size.height, s = size.shortestSide;
    for (int i = 0; i < (draft ? 6 : 14); i++) {
      final o = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
      final r = s * (0.08 + rnd.nextDouble() * 0.22);
      final dark = rnd.nextBool();
      canvas.drawCircle(
          o,
          r,
          Paint()
            ..shader = ui.Gradient.radial(
                o, r, dark ? const [Color(0x224A2A10), Color(0x004A2A10)] : const [Color(0x1CFFF3D6), Color(0x00FFF3D6)]));
    }
    final fibre = Paint()
      ..color = const Color(0x14301E0E)
      ..strokeWidth = 0.8;
    for (int i = 0; i < (draft ? 40 : 140); i++) {
      final o = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
      final a = rnd.nextDouble() * math.pi, l = 8 + rnd.nextDouble() * 32;
      canvas.drawLine(o, o.translate(math.cos(a) * l, math.sin(a) * l), fibre);
    }
    final speck = Paint()..color = const Color(0x14301E0E);
    for (int i = 0; i < (draft ? 700 : 2200); i++) {
      canvas.drawCircle(Offset(rnd.nextDouble() * w, rnd.nextDouble() * h), rnd.nextDouble() * 1.6, speck);
    }
    // Burnt edges: an uneven brown burn creeping in from the border.
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(rect.center, size.longestSide * 0.66,
              const [Color(0x003B1E08), Color(0x003B1E08), Color(0x8C3B1E08)], const [0.0, 0.62, 1.0]));
    for (int i = 0; i < (draft ? 8 : 18); i++) {
      final side = rnd.nextInt(4);
      final f = rnd.nextDouble();
      final o = side == 0 ? Offset(f * w, 0) : (side == 1 ? Offset(f * w, h) : (side == 2 ? Offset(0, f * h) : Offset(w, f * h)));
      final r = s * (0.06 + rnd.nextDouble() * 0.12);
      canvas.drawCircle(o, r, Paint()..shader = ui.Gradient.radial(o, r, const [Color(0x663B1E08), Color(0x003B1E08)]));
    }
  }

  // ------------------------------------------------------------ texts

  /// Big condensed caps lying on the map (under routes, pins and charts).
  void paintTexts(Canvas canvas) {
    for (final t in g.texts) {
      final raw = _raw(t.from, t.to);
      if (raw <= 0) continue;
      final (x, y, vis) = v.project(t.lon, t.lat);
      if (!vis) continue;
      final a = _ease(raw);
      final rz = t.refZoom;
      final size = t.size * (rz == null ? 1.0 : v.zoom / rz);
      if (size < 2 || size > 3000) continue;
      final text = t.text.toUpperCase();
      final argb = t.color ?? st.labelColor;
      final spacing = size * t.spacing * (1 + (1 - a) * 0.9); // tracks in while it appears
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: FontCatalog.resolve(g.font, text),
            fontSize: size,
            fontWeight: FontWeight.w800,
            height: 1.0,
            letterSpacing: spacing,
            color: _c(argb, a * 0.92),
            shadows: [
              Shadow(color: Color.fromRGBO(0, 0, 0, (_lum(argb) > 0.5 ? 0.45 : 0.18) * a), blurRadius: size * 0.22, offset: Offset(size * 0.03, size * 0.07)),
            ],
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(x, y);
      if (t.rotate != 0) canvas.rotate(t.rotate * math.pi / 180);
      tp.paint(canvas, Offset(-tp.width / 2 + spacing / 2, -tp.height / 2));
      canvas.restore();
    }
  }

  void _label(Canvas canvas, String text, Offset at, double size, double a, {double ax = 0}) {
    if (a <= 0 || text.isEmpty) return;
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: FontCatalog.resolve(g.font, text),
          fontSize: size,
          fontWeight: FontWeight.w700,
          letterSpacing: size * 0.06,
          color: _c(st.labelColor, a),
          shadows: [Shadow(color: _c(st.labelShadow, a), blurRadius: size * 0.25, offset: Offset(0, size * 0.05))],
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(at.dx - tp.width / 2 + ax * tp.width / 2, at.dy - tp.height / 2));
  }

  // ------------------------------------------------------------ charts

  /// 3D charts standing on the map at their [lon, lat].
  void paintCharts(Canvas canvas) {
    for (final c in g.charts) {
      final raw = _raw(c.from, c.to);
      if (raw <= 0 || c.values.isEmpty) continue;
      final (x, y, vis) = v.project(c.lon, c.lat);
      if (!vis) continue;
      if (c.kind == 'pie') {
        _pie(canvas, c, Offset(x, y), raw);
      } else {
        _bars(canvas, c, Offset(x, y), raw, round: c.kind == 'column');
      }
    }
  }

  /// Opens a group that fades in with [appear] (0..1). Close with canvas.restore().
  void _group(Canvas canvas, double appear) {
    if (appear < 0.999) {
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, appear));
    } else {
      canvas.save();
    }
  }

  void _pie(Canvas canvas, GeoChart c, Offset base, double raw) {
    final total = c.values.fold<double>(0, (s, x) => s + x);
    if (total <= 0) return;
    final grow = _ease(raw);
    final appear = (raw / 0.18).clamp(0.0, 1.0).toDouble();
    final rx = c.size / 2 * (0.86 + 0.14 * _ease(appear));
    final ry = rx * 0.5; // the disc is tilted away from the viewer
    final th = (c.height ?? c.size * 0.16) * (0.35 + 0.65 * grow);
    final cx = base.dx, by = base.dy; // centre of the bottom face
    final ty = by - th; // centre of the top face
    const start = -math.pi / 2;
    final sweep = 2 * math.pi * grow;
    final end = start + sweep;
    Offset pt(double ang, double yc) => Offset(cx + rx * math.cos(ang), yc + ry * math.sin(ang));
    Path sector(double a0, double a1) {
      final p = Path()..moveTo(cx, ty);
      final n = math.max(2, ((a1 - a0) / 0.07).ceil());
      for (int k = 0; k <= n; k++) {
        final q = pt(a0 + (a1 - a0) * k / n, ty);
        p.lineTo(q.dx, q.dy);
      }
      return p..close();
    }

    _group(canvas, appear);
    // Soft contact shadow on the map.
    canvas.drawOval(
        Rect.fromCenter(center: Offset(cx + rx * 0.10, by + ry * 0.24), width: rx * 2.15, height: ry * 2.15),
        Paint()
          ..color = const Color(0x73000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 + th * 0.45));

    // Slices (growing clockwise from the back).
    final a0s = <double>[], a1s = <double>[];
    final idx = <int>[];
    var at = start;
    for (int i = 0; i < c.values.length; i++) {
      if (c.values[i] <= 0) continue;
      final sw = c.values[i] / total * sweep;
      a0s.add(at);
      a1s.add(at + sw);
      idx.add(i);
      at += sw;
    }
    if (idx.isEmpty) {
      canvas.restore();
      return;
    }
    // The cut face at the growing end (seen while it faces the viewer).
    if (grow < 0.999 && math.cos(end) > 0) {
      final col = Color.lerp(Color(c.colorAt(idx.last)), Colors.black, 0.5)!;
      final e0 = pt(end, ty), e1 = pt(end, by);
      canvas.drawPath(
          Path()
            ..moveTo(cx, ty)
            ..lineTo(e0.dx, e0.dy)
            ..lineTo(e1.dx, e1.dy)
            ..lineTo(cx, by)
            ..close(),
          Paint()..color = col);
    }
    // Side walls: the front half of the rim (angles 0..π).
    for (int s = 0; s < idx.length; s++) {
      final lo = math.max(a0s[s], 0.0), hi = math.min(a1s[s], math.pi);
      if (hi - lo <= 1e-4) continue;
      final col = Color(c.colorAt(idx[s]));
      final n = math.max(2, ((hi - lo) / 0.07).ceil());
      final wall = Path();
      for (int k = 0; k <= n; k++) {
        final q = pt(lo + (hi - lo) * k / n, ty);
        if (k == 0) {
          wall.moveTo(q.dx, q.dy);
        } else {
          wall.lineTo(q.dx, q.dy);
        }
      }
      for (int k = n; k >= 0; k--) {
        final q = pt(lo + (hi - lo) * k / n, by);
        wall.lineTo(q.dx, q.dy);
      }
      wall.close();
      canvas.drawPath(
          wall,
          Paint()
            ..shader = ui.Gradient.linear(Offset(cx - rx, by), Offset(cx + rx, by),
                [Color.lerp(col, Colors.black, 0.22)!, Color.lerp(col, Colors.black, 0.52)!]));
    }
    // Top faces.
    for (int s = 0; s < idx.length; s++) {
      if (a1s[s] - a0s[s] <= 1e-4) continue;
      canvas.drawPath(sector(a0s[s], a1s[s]), Paint()..color = Color(c.colorAt(idx[s])));
    }
    // Painted light across the whole top, slice separators and a lit rim.
    if (sweep > 1e-3) {
      canvas.drawPath(
          sector(start, end),
          Paint()
            ..shader = ui.Gradient.linear(Offset(cx - rx, ty - ry), Offset(cx + rx, ty + ry),
                const [Color(0x40FFFFFF), Color(0x00FFFFFF), Color(0x26000000)], const [0.0, 0.5, 1.0]));
      final sep = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0x59FFFFFF);
      if (idx.length > 1) {
        for (int s = 0; s < idx.length; s++) {
          canvas.drawLine(Offset(cx, ty), pt(a0s[s], ty), sep);
        }
      }
      final rim = Path();
      final n = math.max(2, (sweep / 0.07).ceil());
      for (int k = 0; k <= n; k++) {
        final q = pt(start + sweep * k / n, ty);
        if (k == 0) {
          rim.moveTo(q.dx, q.dy);
        } else {
          rim.lineTo(q.dx, q.dy);
        }
      }
      canvas.drawPath(
          rim,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = const Color(0x66FFFFFF));
    }
    // Labels round the rim, at their final places, as the sweep passes them.
    final ls = g.labelSize * 0.5;
    var cum = 0.0;
    for (int i = 0; i < c.values.length; i++) {
      final val = c.values[i];
      if (val <= 0) continue;
      final mid = start + 2 * math.pi * (cum + val / 2) / total;
      cum += val;
      if (i >= c.labels.length || c.labels[i].isEmpty) continue;
      final la = ((end - mid) / 0.6).clamp(0.0, 1.0).toDouble();
      final cs = math.cos(mid), sn = math.sin(mid);
      final pad = ls * 0.9;
      final o = Offset(cx + (rx + pad) * cs, ty + (ry + pad * 0.8) * sn + (sn > 0 ? th : 0));
      _label(canvas, c.labels[i].toUpperCase(), o, ls, la, ax: cs);
    }
    canvas.restore();
  }

  void _bars(Canvas canvas, GeoChart c, Offset base, double raw, {required bool round}) {
    final n = c.values.length;
    final maxV = c.values.fold<double>(0, (m, x) => math.max(m, x));
    if (n == 0 || maxV <= 0) return;
    final appear = (raw / 0.15).clamp(0.0, 1.0).toDouble();
    const gap = 0.38; // space between bars, in bar widths
    final w = c.size / (n + (n - 1) * gap);
    final full = c.height ?? c.size * 0.9;
    final left = base.dx - c.size / 2;
    final by = base.dy;
    final d = round ? 0.0 : w * 0.34; // depth of a box bar
    final ry = w / 2 * 0.36; // tilt of a round column's caps
    final ls = g.labelSize * 0.42;
    // Each bar starts a little after the one before it and they overlap in time.
    double riseOf(int i) {
      final lag = n <= 1 ? 0.0 : 0.5 * i / (n - 1);
      return _ease((raw * 1.5 - lag).clamp(0.0, 1.0).toDouble());
    }

    _group(canvas, appear);
    for (int i = 0; i < n; i++) {
      final rise = full * c.values[i] / maxV * riseOf(i);
      final x0 = left + i * w * (1 + gap);
      canvas.drawOval(
          Rect.fromLTWH(x0 - w * 0.12, by - w * 0.16, w * 1.5 + rise * 0.22, w * 0.46),
          Paint()
            ..color = const Color(0x66000000)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 + w * 0.12));
    }
    for (int i = 0; i < n; i++) {
      final gi = riseOf(i);
      final rise = full * c.values[i] / maxV * gi;
      final x0 = left + i * w * (1 + gap), x1 = x0 + w;
      final top = by - rise;
      final col = Color(c.colorAt(i));
      double labelY;
      if (round) {
        final rx = w / 2, mx = x0 + rx;
        final body = Path()
          ..moveTo(x0, top)
          ..lineTo(x0, by);
        for (int k = 1; k < 16; k++) {
          final ang = math.pi - math.pi * k / 16;
          body.lineTo(mx + rx * math.cos(ang), by + ry * math.sin(ang));
        }
        body
          ..lineTo(x1, by)
          ..lineTo(x1, top)
          ..close();
        canvas.drawPath(
            body,
            Paint()
              ..shader = ui.Gradient.linear(Offset(x0, by), Offset(x1, by), [
                Color.lerp(col, Colors.black, 0.30)!,
                Color.lerp(col, Colors.white, 0.16)!,
                col,
                Color.lerp(col, Colors.black, 0.46)!,
              ], const [
                0.0,
                0.28,
                0.55,
                1.0,
              ]));
        final cap = Rect.fromCenter(center: Offset(mx, top), width: w, height: ry * 2);
        canvas.drawOval(cap, Paint()..color = Color.lerp(col, Colors.white, 0.30)!);
        canvas.drawOval(
            cap,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2
              ..color = const Color(0x55FFFFFF));
        labelY = top - ry - ls * 0.8;
      } else {
        final lift = d * 0.55;
        canvas.drawPath(
            Path()
              ..moveTo(x1, top)
              ..lineTo(x1 + d, top - lift)
              ..lineTo(x1 + d, by - lift)
              ..lineTo(x1, by)
              ..close(),
            Paint()..color = Color.lerp(col, Colors.black, 0.44)!);
        canvas.drawRect(
            Rect.fromLTRB(x0, top, x1, by),
            Paint()
              ..shader = ui.Gradient.linear(
                  Offset(x0, top), Offset(x0, by + 1), [Color.lerp(col, Colors.white, 0.10)!, Color.lerp(col, Colors.black, 0.24)!]));
        canvas.drawPath(
            Path()
              ..moveTo(x0, top)
              ..lineTo(x0 + d, top - lift)
              ..lineTo(x1 + d, top - lift)
              ..lineTo(x1, top)
              ..close(),
            Paint()..color = Color.lerp(col, Colors.white, 0.28)!);
        canvas.drawLine(
            Offset(x0, top),
            Offset(x1, top),
            Paint()
              ..strokeWidth = 1.2
              ..color = const Color(0x59FFFFFF));
        labelY = top - lift - ls * 0.8;
      }
      if (i < c.labels.length && c.labels[i].isNotEmpty) {
        _label(canvas, c.labels[i].toUpperCase(), Offset(x0 + w / 2 + d / 2, labelY), ls, ((gi - 0.55) / 0.45).clamp(0.0, 1.0).toDouble());
      }
    }
    canvas.restore();
  }

  // ------------------------------------------------------------ routes

  /// Light pulses travelling along the drawn part of a route (rivers, supply lines).
  void paintFlow(Canvas canvas, Path path, GeoRoute r) {
    if (r.flow == 0) return;
    final w = math.max(0.5, r.width);
    final period = w * 16, len = w * 5;
    final shift = (local * r.flow * w * 9) % period;
    final pulses = Path();
    for (final m in path.computeMetrics()) {
      for (var d = shift - period; d < m.length; d += period) {
        final s = math.max(0.0, d), e = math.min(m.length, d + len);
        if (e - s > 0.5) pulses.addPath(m.extractPath(s, e), Offset.zero);
      }
    }
    final hot = Color.lerp(Color(r.color), Colors.white, 0.75)!;
    canvas.drawPath(
        pulses,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 1.9
          ..strokeCap = StrokeCap.round
          ..color = hot.withValues(alpha: 0.5)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.9));
    canvas.drawPath(
        pulses,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.5
          ..strokeCap = StrokeCap.round
          ..color = hot.withValues(alpha: 0.95));
  }

  /// Small teeth of an advancing front line, on the left of its direction.
  void paintFront(Canvas canvas, Path path, GeoRoute r) {
    final w = math.max(0.5, r.width);
    final s = w * 1.7, gap = s * 2.6;
    final teeth = Path();
    for (final m in path.computeMetrics()) {
      for (var d = gap * 0.5; d < m.length - s * 0.5; d += gap) {
        final t = m.getTangentForOffset(d);
        if (t == null) continue;
        final u = t.vector, p = t.position;
        final nx = u.dy, ny = -u.dx; // left of travel on screen
        teeth.moveTo(p.dx - u.dx * s * 0.6, p.dy - u.dy * s * 0.6);
        teeth.lineTo(p.dx + nx * s, p.dy + ny * s);
        teeth.lineTo(p.dx + u.dx * s * 0.6, p.dy + u.dy * s * 0.6);
        teeth.close();
      }
    }
    canvas.drawPath(teeth, Paint()..color = Color(r.color));
  }
}
