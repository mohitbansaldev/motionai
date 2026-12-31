import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/model/layer.dart';

double _p(Effect e, String k, double t, double d, [int i = 0]) {
  final a = e.params[k];
  if (a == null) return d;
  final v = a.valueAt(t);
  return i < v.length ? v[i] : d;
}

Color _c(Effect e, String k, double t) => Color.fromARGB(
    255, _p(e, k, t, 255).round().clamp(0, 255), _p(e, k, t, 255, 1).round().clamp(0, 255), _p(e, k, t, 255, 2).round().clamp(0, 255));

/// win-60: "Glow Behind": light that melts into the place behind the layer (no
/// edge, no ring), off centre, with a thin light on the side it comes from.
/// It grows in with the layer, then breathes a little.
Widget auraFx(Effect e, Widget child, Layer l, double time, {bool cheap = false}) {
  final amount = (_p(e, 'amount', time, 60) / 100).clamp(0.0, 1.0);
  if (amount <= 0) return child;
  final grow = _p(e, 'grow', time, 0.8), local = time - l.start;
  final g = grow <= 0 ? 1.0 : 1 - math.pow(1 - (local / grow).clamp(0.0, 1.0), 3).toDouble();
  if (g <= 0) return child;
  final breath = 1 + _p(e, 'breathe', time, 6) / 100 * math.sin(local * 1.3);
  final side = math.max(40.0, math.min(l.width, l.height));
  final d = side * 1.65 * _p(e, 'size', time, 100) / 100 * (0.6 + 0.4 * g) * breath;
  final x = _p(e, 'x', time, 10), y = _p(e, 'y', time, 8);
  final color = _c(e, 'color', time);
  final rim = (_p(e, 'rim', time, 70) / 100).clamp(0.0, 1.0);
  final off = (side * 0.006).clamp(1.5, 8.0).toDouble();
  // A bell curve in steps: the light runs out without a line where it ends.
  final stops = [for (int i = 0; i <= 24; i++) i / 24];
  final colors = [for (final s in stops) color.withValues(alpha: amount * g * (s >= 1 ? 0 : (math.exp(-4.2 * s * s) - math.exp(-4.2)) / (1 - math.exp(-4.2))))];
  Widget shape(Color c) => ColorFiltered(colorFilter: ColorFilter.mode(c, BlendMode.srcIn), child: child);
  Widget soft(Widget w, double s) => ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: s, sigmaY: s, tileMode: TileMode.decal), child: w);
  return Stack(clipBehavior: Clip.none, children: [
    Positioned(
      left: l.width * (0.5 + x / 100) - d / 2,
      top: l.height * (0.5 + y / 100) - d / 2,
      width: d,
      height: d,
      child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(colors: colors, stops: stops)))),
    ),
    if (!cheap) IgnorePointer(child: Opacity(opacity: (0.28 * amount * g).clamp(0.0, 1.0), child: soft(shape(color), side * 0.07))),
    if (rim > 0)
      IgnorePointer(
        child: Transform.translate(
          offset: Offset(x >= 0 ? off : -off, -off * 0.4),
          child: Opacity(opacity: (rim * g).clamp(0.0, 1.0), child: soft(shape(_c(e, 'rim_color', time)), math.max(0.8, off * 0.5))),
        ),
      ),
    child,
  ]);
}

/// Where the light is after [q] rounds (0..1) of a w×h box, as an angle from
/// its middle: even speed along the edge, not faster on the long sides.
double edgeAngle(double q, double w, double h) {
  var s = (q - q.floorToDouble()) * 2 * (w + h);
  double x, y;
  if (s < w) {
    (x, y) = (s - w / 2, -h / 2);
  } else if ((s -= w) < h) {
    (x, y) = (w / 2, s - h / 2);
  } else if ((s -= h) < w) {
    (x, y) = (w / 2 - s, h / 2);
  } else {
    s -= w;
    (x, y) = (-w / 2, h / 2 - s);
  }
  return math.atan2(y, x);
}

/// win-60: "Light Round The Edge": a streak that runs round the outline of
/// whatever the layer shows (a shape, a cut-out person, a scene) and follows it.
Widget edgeLightFx(Effect e, Widget child, Layer l, double time, {bool cheap = false}) {
  final w = _p(e, 'width', time, 5).clamp(0.5, 60.0).toDouble();
  final glow = (_p(e, 'glow', time, 60) / 100).clamp(0.0, 1.0);
  final base = (_p(e, 'base', time, 12) / 100).clamp(0.0, 1.0);
  final len = (_p(e, 'length', time, 22) / 100).clamp(0.02, 1.0);
  final speed = _p(e, 'speed', time, 0.35);
  final color = _c(e, 'color', time);
  final q = (time - l.start) * speed;
  final head = edgeAngle(q, l.width, l.height);
  final back = speed < 0 ? -1.0 : 1.0;
  final tail = edgeAngle(q - len * back, l.width, l.height);
  var span = ((head - tail) * back) % (2 * math.pi);
  if (span <= 0 || len >= 1) span = 2 * math.pi;
  final f = (span / (2 * math.pi)).clamp(0.01, 1.0).toDouble();
  final hot = Color.lerp(color, Colors.white, 0.65)!;
  final clear = color.withValues(alpha: 0);
  // Going round clockwise the streak lies just before the head (end of the sweep); backwards just after it.
  final (colors, stops) = back > 0
      ? ([clear, clear, color, hot, clear], <double>[0.0, 1 - f, 1 - f * 0.3, 1 - math.min(0.02, f * 0.2), 1.0])
      : ([clear, hot, color, clear, clear], <double>[0.0, math.min(0.02, f * 0.2), f * 0.3, f, 1.0]);
  final pad = w * 4 + glow * 40 + 4;
  final outline = ImageFiltered(
    imageFilter: ui.ImageFilter.dilate(radiusX: w, radiusY: w),
    child: ColorFiltered(colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn), child: child),
  );
  Widget lit() => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => SweepGradient(colors: colors, stops: stops, transform: GradientRotation(head)).createShader(r),
        child: Padding(padding: EdgeInsets.all(pad), child: outline),
      );
  Widget around(Widget x) => Positioned(left: -pad, top: -pad, right: -pad, bottom: -pad, child: IgnorePointer(child: x));
  return Stack(clipBehavior: Clip.none, children: [
    if (glow > 0 && !cheap)
      around(Opacity(
        opacity: glow,
        child: ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 4 + glow * 9, sigmaY: 4 + glow * 9, tileMode: TileMode.decal), child: lit()),
      )),
    if (base > 0) IgnorePointer(child: Opacity(opacity: base, child: ColorFiltered(colorFilter: ColorFilter.mode(color, BlendMode.srcIn), child: outline))),
    around(lit()),
    child,
  ]);
}
