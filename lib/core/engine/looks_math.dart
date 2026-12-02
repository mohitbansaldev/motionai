import 'dart:math' as math;

import 'fx_math.dart';

/// v4-looks: pure, deterministic maths behind the colour / texture / layer-style
/// effects (`curves`, `color_keep`, `halftone`, `burnt_edges`, …) and the
/// `repeater` op. No Flutter imports, so everything here is unit-testable and
/// export frames match the preview.
class LooksMath {
  LooksMath._();

  /// The effect types drawn by lib/ui/preview/fx/looks_painters.dart.
  static const types = ['curves', 'color_keep', 'tv_scan', 'dust_scratches', 'halftone', 'burnt_edges', 'inner_shadow', 'bevel'];

  /// Those whose look depends only on their params (content cache, see LayerSig).
  static const paramFx = {'curves', 'color_keep', 'halftone', 'burnt_edges', 'inner_shadow', 'bevel'};

  /// Straight segments a curve is drawn with (one draw pass each).
  static const curveSegments = 8;

  static const _lr = 0.2126, _lg = 0.7152, _lb = 0.0722;

  static double _unit(double v) => v < 0 ? 0.0 : (v > 1 ? 1.0 : v);

  // ------------------------------------------------------------------ curves

  /// A tone curve through control points: [pts] are the OUTPUT levels (0..100)
  /// at evenly spaced inputs (5 points = inputs 0, 25, 50, 75, 100 %). [x] and
  /// the result are 0..1. Monotone cubic through the points (no overshoot).
  static double curveAt(List<double> pts, double x) {
    final n = pts.length;
    final xc = _unit(x);
    if (n == 0) return xc;
    double y(int k) => _unit(pts[k < 0 ? 0 : (k > n - 1 ? n - 1 : k)] / 100);
    if (n == 1) return y(0);
    final t = xc * (n - 1);
    final i = math.min(n - 2, t.floor());
    final f = t - i;
    double tangent(int k) {
      if (k <= 0) return y(1) - y(0);
      if (k >= n - 1) return y(n - 1) - y(n - 2);
      final a = y(k) - y(k - 1), b = y(k + 1) - y(k);
      if (a * b <= 0) return 0;
      final d = (a + b) / 2;
      final double lim = 3 * math.min(a.abs(), b.abs());
      return d.abs() > lim ? (d < 0 ? -lim : lim) : d;
    }

    final y0 = y(i), y1 = y(i + 1), m0 = tangent(i), m1 = tangent(i + 1);
    final f2 = f * f, f3 = f2 * f;
    final v = (2 * f3 - 3 * f2 + 1) * y0 + (f3 - 2 * f2 + f) * m0 + (-2 * f3 + 3 * f2) * y1 + (f3 - f2) * m1;
    return _unit(v);
  }

  /// The combined curve of one colour channel, [channel] after [master], as
  /// [segments] + 1 output levels (0..1) at evenly spaced inputs, mixed with
  /// the straight line by [amount] (0..1). Never decreasing: a curve is drawn
  /// as a sum of rising ramps, so a falling part is flattened.
  static List<double> curveLut(List<double> master, List<double> channel, {double amount = 1, int segments = curveSegments}) {
    final a = _unit(amount);
    final out = <double>[];
    var prev = 0.0;
    for (int k = 0; k <= segments; k++) {
      final x = k / segments;
      var v = curveAt(channel, curveAt(master, x));
      v = x + (v - x) * a;
      if (v < prev) v = prev;
      out.add(v);
      prev = v;
    }
    return out;
  }

  /// True when the three channel curves ([curveLut]) leave the picture as it is.
  static bool curvesAreIdentity(List<List<double>> luts) {
    for (final lut in luts) {
      final n = lut.length - 1;
      for (int k = 0; k <= n; k++) {
        if ((lut[k] - k / n).abs() > 0.002) return false;
      }
    }
    return true;
  }

  /// Colour matrix of pass [i]: every channel becomes how far it is through
  /// segment [i] (0 below it, 1 above it); alpha is forced to 1.
  static List<double> curveRampMatrix(int i, int segments) {
    final n = segments.toDouble(), off = -i * 255.0;
    return [
      n, 0, 0, 0, off, //
      0, n, 0, 0, off, //
      0, 0, n, 0, off, //
      0, 0, 0, 0, 255,
    ];
  }

  /// Colour matrix applied after [curveRampMatrix] of pass [i]: scales each
  /// channel by the rise of its curve over that segment (pass 0 also adds the
  /// curve's level at black). The passes are added together.
  static List<double> curveRiseMatrix(List<List<double>> luts, int i) {
    double rise(int c) => math.max(0.0, luts[c][i + 1] - luts[c][i]);
    double base(int c) => i == 0 ? luts[c][0] * 255 : 0.0;
    return [
      rise(0), 0, 0, 0, base(0), //
      0, rise(1), 0, 0, base(1), //
      0, 0, rise(2), 0, base(2), //
      0, 0, 0, 1, 0,
    ];
  }

  /// What the passes add up to for input level [x] (0..1) of channel [c]:
  /// the piecewise-linear curve through the [curveLut] levels.
  static double curveSum(List<List<double>> luts, int c, double x) {
    final lut = luts[c];
    final n = lut.length - 1;
    var v = lut[0];
    for (int i = 0; i < n; i++) {
      v += _unit(n * x - i) * math.max(0.0, lut[i + 1] - lut[i]);
    }
    return _unit(v);
  }

  // -------------------------------------------------------------- color_keep

  /// Unit vectors (d, e) spanning the colour plane (both sum to zero, so any
  /// grey projects to 0): d points at the hue of [rgb] (0..255), e is a
  /// quarter turn from it. A grey key falls back to red.
  static (List<double>, List<double>) hueBasis(List<double> rgb) {
    final mean = (rgb[0] + rgb[1] + rgb[2]) / 3;
    var d = [rgb[0] - mean, rgb[1] - mean, rgb[2] - mean];
    var len = math.sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2]);
    if (len < 1e-3) {
      d = [2.0, -1.0, -1.0];
      len = math.sqrt(6.0);
    }
    d = [d[0] / len, d[1] / len, d[2] / len];
    const k = 0.5773502691896258; // 1 / √3
    final e = [(d[2] - d[1]) * k, (d[0] - d[2]) * k, (d[1] - d[0]) * k];
    return (d, e);
  }

  /// The two linear weights whose clamped products make the "keep" mask of
  /// `color_keep`: a pixel is kept when its hue lies within [toleranceDeg] of
  /// the key's. [softness] 0..100 widens the falloff (and lets pale colours
  /// fade out more gently).
  static (List<double>, List<double>) keepWeights(List<double> rgb, double toleranceDeg, double softness) {
    final (d, e) = hueBasis(rgb);
    final tol = toleranceDeg < 3 ? 3.0 : (toleranceDeg > 85 ? 85.0 : toleranceDeg);
    final inv = 1 / math.tan(tol * math.pi / 180);
    final s = 1 - _unit(softness / 100);
    final gain = 3 + 37 * s * s;
    return (
      [for (int i = 0; i < 3; i++) gain * (d[i] - e[i] * inv)],
      [for (int i = 0; i < 3; i++) gain * (d[i] + e[i] * inv)],
    );
  }

  /// How much of a pixel's colour `color_keep` keeps (0 = black & white,
  /// 1 = untouched). [pixel] and [key] are RGB 0..255.
  static double keepMask(List<double> pixel, List<double> key, double toleranceDeg, double softness) {
    final (a, b) = keepWeights(key, toleranceDeg, softness);
    double dot(List<double> w) => (w[0] * pixel[0] + w[1] * pixel[1] + w[2] * pixel[2]) / 255;
    return _unit(dot(a)) * _unit(dot(b));
  }

  static List<double> _satRows(double s) {
    final sr = _lr * (1 - s), sg = _lg * (1 - s), sb = _lb * (1 - s);
    return [
      sr + s, sg, sb, 0, 0, //
      sr, sg + s, sb, 0, 0, //
      sr, sg, sb + s, 0, 0,
    ];
  }

  /// Black & white (mixed with the original by [amount] 0..1), alpha forced to 1.
  static List<double> keepGreyMatrix(double amount) => [..._satRows(1 - _unit(amount)), 0, 0, 0, 0, 255];

  /// The kept colour (saturation × (1 + [boost] / 100)) with the first mask
  /// weight [w] written into alpha.
  static List<double> keepColorMatrix(List<double> w, double boost) =>
      [..._satRows(1 + _unit(boost / 100)), w[0], w[1], w[2], 0, 0];

  /// Only alpha: the second mask weight [w] (drawn with dstIn).
  static List<double> keepAlphaMatrix(List<double> w) => [
        1, 0, 0, 0, 0, //
        0, 1, 0, 0, 0, //
        0, 0, 1, 0, 0, //
        w[0], w[1], w[2], 0, 0,
      ];

  // ---------------------------------------------------------------- halftone

  /// Half-strength luminance with alpha forced to 1 (the dot pattern, also
  /// half strength, is added on top; the sum is then cut at mid grey).
  static List<double> halftoneLumaMatrix() => const [
        _lr / 2, _lg / 2, _lb / 2, 0, 0, //
        _lr / 2, _lg / 2, _lb / 2, 0, 0, //
        _lr / 2, _lg / 2, _lb / 2, 0, 0, //
        0, 0, 0, 0, 255,
      ];

  /// Contrast about mid grey that turns luminance + pattern into dots:
  /// [sharpness] 0..100, [cell] = dot cell in image pixels (sharper dots need
  /// more gain on bigger cells).
  static List<double> halftoneCutMatrix(double sharpness, double cell) {
    final hi = math.max(4.0, cell * 1.4);
    final k = 2 + (hi - 2) * _unit(sharpness / 100);
    final off = 127.5 * (1 - k);
    return [
      k, 0, 0, 0, off, //
      0, k, 0, 0, off, //
      0, 0, k, 0, off, //
      0, 0, 0, 1, 0,
    ];
  }

  /// Share of a dot cell covered by ink for a flat luminance [l] (0..1) once
  /// the dots are fully sharp: black prints solid, white prints nothing.
  static double halftoneInk(double l) => 1 - _unit(l);

  // ------------------------------------------------------------- burnt edges

  static double _pnoise(double u, int period, int seed) {
    final i = u.floor();
    final f = u - i;
    final s = f * f * (3 - 2 * f);
    final p = math.max(1, period);
    final a = hash01(((i % p) + p) % p, seed), b = hash01((((i + 1) % p) + p) % p, seed);
    return a + (b - a) * s;
  }

  /// Greatest depth (px) the burn eats into a [w]×[h] box at [amount] 0..100.
  static double burntDepth(double w, double h, double amount) => _unit(amount / 100) * 0.14 * math.min(w, h);

  /// The burnt outline of a [w]×[h] box as a closed polygon [x0, y0, x1, y1, …]
  /// (clockwise from the top edge): a rounded rectangle eaten inward by smooth
  /// bites plus fine jaggies ([roughness] 0..100). Same result on every run.
  static List<double> burntOutline(double w, double h, double amount, double roughness, int seed) {
    final depth = burntDepth(w, h, amount);
    if (depth <= 0.01 || w <= 0 || h <= 0) return [0, 0, w, 0, w, h, 0, h];
    final rough = _unit(roughness / 100);
    final rad = math.min(depth * 1.6, math.min(w, h) * 0.3);
    final sx = math.max(0.0, w - 2 * rad), sy = math.max(0.0, h - 2 * rad);
    final arc = math.pi / 2 * rad;
    final per = 2 * (sx + sy) + 4 * arc;
    final count = (per / math.max(3.0, math.min(w, h) / 180)).round().clamp(48, 900).toInt();
    final big = math.max(6, (per / (depth * 5)).round());
    final mid = big * 3, fine = big * 11;
    final out = <double>[];
    for (int k = 0; k < count; k++) {
      final u = k / count;
      var s = u * per;
      double x = 0, y = 0, nx = 0, ny = -1;
      // top edge → top-right arc → right edge → … (clockwise), normals point out.
      void arcAt(double cx, double cy, double a0, double t) {
        final a = a0 + t * math.pi / 2;
        nx = math.cos(a);
        ny = math.sin(a);
        x = cx + nx * rad;
        y = cy + ny * rad;
      }

      if (s < sx) {
        x = rad + s;
        y = 0;
      } else if ((s -= sx) < arc) {
        arcAt(w - rad, rad, -math.pi / 2, s / arc);
      } else if ((s -= arc) < sy) {
        x = w;
        y = rad + s;
        nx = 1;
        ny = 0;
      } else if ((s -= sy) < arc) {
        arcAt(w - rad, h - rad, 0, s / arc);
      } else if ((s -= arc) < sx) {
        x = w - rad - s;
        y = h;
        nx = 0;
        ny = 1;
      } else if ((s -= sx) < arc) {
        arcAt(rad, h - rad, math.pi / 2, s / arc);
      } else if ((s -= arc) < sy) {
        x = 0;
        y = h - rad - s;
        nx = -1;
        ny = 0;
      } else {
        s -= sy;
        arcAt(rad, rad, math.pi, arc <= 0 ? 0.0 : s / arc);
      }
      final n = 0.55 * _pnoise(u * big, big, seed + 1) +
          (0.2 + 0.25 * rough) * _pnoise(u * mid, mid, seed + 2) +
          0.3 * rough * _pnoise(u * fine, fine, seed + 3);
      final inset = depth * (0.12 + 0.88 * _unit(n / (0.75 + 0.55 * rough)));
      out
        ..add((x - nx * inset).clamp(0.0, w).toDouble())
        ..add((y - ny * inset).clamp(0.0, h).toDouble());
    }
    return out;
  }

  // ---------------------------------------------------------- film damage

  /// The film frame number at [time] for [fps] frames a second (dust and
  /// scratches change once per film frame, not once per video frame).
  static int filmFrame(double time, double fps) => (time * (fps < 1 ? 1.0 : fps)).floor();

  // ---------------------------------------------------------------- repeater

  /// Transform of copy [i] (0 = the original) of a repeater that compounds
  /// [offset] px, [rotation]° and [scale] % per copy, like the After Effects
  /// shape repeater: (dx, dy, extra rotation °, scale multiplier).
  static (double, double, double, double) repeaterStep(int i, List<double> offset, double rotation, double scale) {
    final s = scale / 100;
    var dx = 0.0, dy = 0.0, k = 1.0;
    final ox = offset.isEmpty ? 0.0 : offset[0], oy = offset.length > 1 ? offset[1] : 0.0;
    for (int j = 0; j < i; j++) {
      final a = j * rotation * math.pi / 180;
      dx += (ox * math.cos(a) - oy * math.sin(a)) * k;
      dy += (ox * math.sin(a) + oy * math.cos(a)) * k;
      k *= s;
    }
    return (dx, dy, i * rotation, k);
  }

  /// Opacity multiplier of copy [i] of [copies] fading to [opacityEnd] % at the last copy.
  static double repeaterOpacity(int i, int copies, double opacityEnd) {
    if (copies <= 1) return 1;
    final e = _unit(opacityEnd / 100);
    return 1 + (e - 1) * i / (copies - 1);
  }

  // ------------------------------------------------------------ stroke taper

  /// Width factor (0.04..1) of a tapered stroke at [u] (0..1 along the visible
  /// path): thin at the start over [startPct] % of the length and at the end
  /// over [endPct] %.
  static double taperAt(double u, double startPct, double endPct) {
    final a = _unit(startPct / 100), b = _unit(endPct / 100);
    var k = 1.0;
    if (a > 0 && u < a) k = math.min(k, u / a);
    if (b > 0 && u > 1 - b) k = math.min(k, (1 - u) / b);
    // Ease the tip so it reads as a pen lifting, not a wedge.
    k = math.sin(_unit(k) * math.pi / 2);
    return k < 0.04 ? 0.04 : k;
  }
}
