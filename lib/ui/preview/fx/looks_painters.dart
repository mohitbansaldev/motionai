import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' hide Layer;
import 'package:flutter/widgets.dart';

import '../../../core/engine/fx_math.dart';
import '../../../core/engine/looks_math.dart';
import '../../../core/model/layer.dart';
import 'export_cache.dart'; // win-56
import 'offscreen.dart';
import 'realism_painters.dart' show drawChannelPlus;

// v4-looks: renderers for the colour / texture / layer-style effects
// (lib/core/model/effects_catalog.dart, v4-looks block): curves, color_keep,
// tv_scan, dust_scratches, halftone, burnt_edges, inner_shadow, bevel.
// Everything is a pure function of the effect params, the layer and the
// time, so preview and export match.

/// The v4-looks effect [e] around [child] ([l]'s content box), or null when
/// [e] is not one of them.
Widget? looksEffect(Effect e, Widget child, Layer l, double time, {required bool draft, required bool playing}) {
  double p(String k, [int i = 0]) {
    final ap = e.params[k];
    if (ap == null) return 0;
    final v = ap.valueAt(time);
    return i < v.length ? v[i] : v[0];
  }

  List<double> vec(String k) => e.params[k]?.valueAt(time) ?? const <double>[];
  List<double> v3(String k) => [p(k, 0), p(k, 1), p(k, 2)];
  Color rgb(String k) =>
      Color.fromARGB(255, p(k, 0).round().clamp(0, 255), p(k, 1).round().clamp(0, 255), p(k, 2).round().clamp(0, 255));
  final cheap = draft && playing;
  final seed = stableHash(e.id) & 0xFFFF;
  final maxSide = cheap ? 960.0 : (draft ? 1600.0 : 3000.0);
  Widget snap(List<double> params, {List<double> colors = const <double>[], double t = 0}) =>
      LooksSnapshot(kind: e.type, params: params, colors: colors, time: t, maxSide: maxSide, draft: draft, child: child);
  Widget over(CustomPainter painter) => Stack(children: [
        child,
        Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: painter))),
      ]);

  switch (e.type) {
    case 'curves':
      final a = (p('amount') / 100).clamp(0.0, 1.0).toDouble();
      if (a <= 0.001) return child;
      final master = vec('master');
      final luts = [
        for (final k in const ['red', 'green', 'blue']) LooksMath.curveLut(master, vec(k), amount: a),
      ];
      if (LooksMath.curvesAreIdentity(luts)) return child;
      return snap([for (final lut in luts) ...lut]);
    case 'color_keep':
      final a = (p('amount') / 100).clamp(0.0, 1.0).toDouble();
      if (a <= 0.001) return child;
      return snap([p('tolerance'), p('softness'), p('boost'), a], colors: v3('color'));
    case 'tv_scan':
      if (p('lines') <= 0.05 && p('split') <= 0.05 && p('roll') <= 0.05) return child;
      return snap([p('lines'), p('pitch'), p('split'), p('roll'), p('speed')], t: time);
    case 'dust_scratches':
      if (p('dust') <= 0.05 && p('hairs') <= 0.05 && p('scratches') <= 0.05) return child;
      return over(FilmDamagePainter(
        frame: LooksMath.filmFrame(time, p('fps')),
        dust: p('dust').clamp(0.0, 100.0).toDouble(),
        hairs: p('hairs').clamp(0.0, 100.0).toDouble(),
        scratches: p('scratches').clamp(0.0, 100.0).toDouble(),
        color: rgb('color'),
        seed: seed,
      ));
    case 'halftone':
      final a = (p('amount') / 100).clamp(0.0, 1.0).toDouble();
      if (a <= 0.001) return child;
      return snap([p('size'), p('angle'), p('sharpness'), a], colors: [...v3('ink'), ...v3('paper')]);
    case 'burnt_edges':
      final depth = LooksMath.burntDepth(l.width, l.height, p('amount'));
      if (depth <= 0.01) return child;
      final variant = seed + p('variant').round();
      final outline = LooksMath.burntOutline(l.width, l.height, p('amount'), p('roughness'), variant);
      final sig = Object.hash(l.width, l.height, p('amount'), p('roughness'), variant);
      return Stack(children: [
        ClipPath(clipper: BurntClipper(outline, sig), child: child),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: BurntEdgePainter(outline, sig, depth, (p('char') / 100).clamp(0.0, 1.0).toDouble(), rgb('color')),
            ),
          ),
        ),
      ]);
    case 'inner_shadow':
      if (p('opacity') <= 0.05) return child;
      return snap([p('distance'), p('angle'), p('blur'), p('opacity')], colors: v3('color'));
    case 'bevel':
      if (p('depth') <= 0.05 || (p('highlight') <= 0.05 && p('shadow') <= 0.05)) return child;
      return snap([p('depth'), p('softness'), p('angle'), p('highlight'), p('shadow')]);
    default:
      return null;
  }
}

// ------------------------------------------------------------ snapshot effects

/// Renders its child to an image and draws it through one of the snapshot
/// looks: curves [3 × (segments + 1) curve levels], color_keep [tolerance,
/// softness, boost, amount] + key colour, tv_scan [lines, pitch, split, roll,
/// speed] + time, halftone [size, angle, sharpness, amount] + ink and paper,
/// inner_shadow [distance, angle, blur, opacity] + colour, bevel [depth,
/// softness, angle, highlight, shadow].
class LooksSnapshot extends SingleChildRenderObjectWidget {
  final String kind;
  final List<double> params;
  final List<double> colors;
  final double time;
  final double maxSide;
  final bool draft;

  const LooksSnapshot({
    super.key,
    required this.kind,
    required this.params,
    this.colors = const <double>[],
    this.time = 0,
    this.maxSide = 2048,
    this.draft = false,
    super.child,
  });

  @override
  RenderLooksSnapshot createRenderObject(BuildContext context) =>
      RenderLooksSnapshot(kind, params, colors, time, maxSide, draft)..look = draft ? null : SnapshotScope.of(context);

  @override
  void updateRenderObject(BuildContext context, RenderLooksSnapshot renderObject) =>
      (renderObject..look = draft ? null : SnapshotScope.of(context)).set(kind, params, colors, time, maxSide, draft);
}

class RenderLooksSnapshot extends RenderProxyBox {
  String _kind;
  List<double> _p;
  List<double> _colors;
  double _time;
  double _maxSide;
  bool _draft;

  RenderLooksSnapshot(this._kind, this._p, this._colors, this._time, this._maxSide, this._draft);

  final LayerHandle<OffsetLayer> _holder = LayerHandle<OffsetLayer>(OffsetLayer());
  ui.Image? _image;
  int? look; // win-56: see SnapshotScope
  final EffectPicture _picture = EffectPicture();

  /// The halftone dot cell (grey 0 at the centre → 50% at the corners), built once.
  static ui.Image? _tile;
  static const int _tileSize = 64;

  static bool _same(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void set(String kind, List<double> p, List<double> colors, double time, double maxSide, bool draft) {
    if (kind == _kind && _same(p, _p) && _same(colors, _colors) && time == _time && maxSide == _maxSide && draft == _draft) return;
    _kind = kind;
    _p = p;
    _colors = colors;
    _time = time;
    _maxSide = maxSide;
    _draft = draft;
    markNeedsPaint();
  }

  @override
  void dispose() {
    _picture.dispose();
    _image?.dispose();
    _image = null;
    _holder.layer = null;
    super.dispose();
  }

  double _v(int i, [double d = 0]) => i < _p.length ? _p[i] : d;

  Color _color(int i, [double opacity = 1]) {
    int c(int k) => (i * 3 + k < _colors.length ? _colors[i * 3 + k] : 0.0).round().clamp(0, 255);
    return Color.fromRGBO(c(0), c(1), c(2), opacity.clamp(0.0, 1.0).toDouble());
  }

  List<double> _rgb(int i) => [
        for (int k = 0; k < 3; k++) i * 3 + k < _colors.length ? _colors[i * 3 + k] : 0.0,
      ];

  /// The three channel curves packed in the params (see [looksEffect]).
  List<List<double>> _luts() {
    final n = _p.length ~/ 3;
    return [for (int c = 0; c < 3; c++) _p.sublist(c * n, (c + 1) * n)];
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    // Live video textures cannot be snapshotted: show them unaffected in the
    // preview (export renders decoded frames, which go through the effect).
    if (texturesIn(child).isNotEmpty) {
      context.paintChild(child, offset);
      return;
    }
    final ratio = snapshotRatio(size, _maxSide);
    final q = _draft ? FilterQuality.low : FilterQuality.medium;
    void draw(ui.Image x) => context.canvas.drawImageRect(
        x, Rect.fromLTWH(0, 0, x.width.toDouble(), x.height.toDouble()), offset & size, Paint()..filterQuality = q);
    if (!_draft) {
      final kept = _picture.kept(look, ratio);
      if (kept != null) return draw(kept);
    }
    final img = paintChildToImage(_holder.layer!, child, size, ratio);
    if (img == null) {
      context.paintChild(child, offset);
      return;
    }
    if (!_draft && _picture.worth(outputScale(this), ratio)) {
      _image?.dispose();
      _image = null;
      return draw(_picture.make(img, size, ratio, (canvas, dst) => _passes(canvas, img, dst, q)));
    }
    _image?.dispose();
    _image = img;
    _passes(context.canvas, img, offset & size, q);
  }

  void _passes(Canvas canvas, ui.Image img, Rect dst, FilterQuality q) {
    final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    switch (_kind) {
      case 'curves':
        _paintCurves(canvas, img, src, dst, q);
        break;
      case 'color_keep':
        _paintKeep(canvas, img, src, dst, q);
        break;
      case 'tv_scan':
        _paintScan(canvas, img, src, dst, q);
        break;
      case 'halftone':
        _paintHalftone(canvas, img, src, dst, q);
        break;
      case 'inner_shadow':
        final a = _v(1, 60) * math.pi / 180;
        final d = _v(0, 8);
        canvas.save();
        canvas.clipRect(dst);
        canvas.saveLayer(dst, Paint());
        canvas.drawImageRect(img, src, dst, Paint()..filterQuality = q);
        _innerEdge(canvas, img, src, dst, _color(0, _v(3, 60) / 100), Offset(math.cos(a) * d, math.sin(a) * d), _v(2, 10) * 0.5);
        canvas.restore();
        canvas.restore();
        break;
      case 'bevel':
        final a = _v(2, 60) * math.pi / 180;
        final d = _v(0, 6);
        final o = Offset(math.cos(a) * d, math.sin(a) * d);
        final sigma = _v(1, 4) * 0.5;
        final hi = (_v(3, 55) / 100).clamp(0.0, 1.0).toDouble(), lo = (_v(4, 55) / 100).clamp(0.0, 1.0).toDouble();
        canvas.save();
        canvas.clipRect(dst);
        canvas.saveLayer(dst, Paint());
        canvas.drawImageRect(img, src, dst, Paint()..filterQuality = q);
        // The light travels along o: the edge facing it is lit, the far edge shaded.
        if (lo > 0.001) _innerEdge(canvas, img, src, dst, Color.fromRGBO(0, 0, 0, lo * 0.8), -o, sigma);
        if (hi > 0.001) _innerEdge(canvas, img, src, dst, Color.fromRGBO(255, 255, 255, hi * 0.9), o, sigma);
        canvas.restore();
        canvas.restore();
        break;
      default:
        canvas.drawImageRect(img, src, dst, Paint()..filterQuality = q);
    }
  }

  /// Tone curves: the picture is added up from one clamped ramp per curve
  /// segment (alpha forced to 1 while adding), then cut back to its own alpha.
  void _paintCurves(Canvas canvas, ui.Image img, Rect src, Rect dst, FilterQuality q) {
    final luts = _luts();
    final n = luts[0].length - 1;
    if (n < 1) {
      canvas.drawImageRect(img, src, dst, Paint()..filterQuality = q);
      return;
    }
    canvas.save();
    canvas.clipRect(dst);
    canvas.saveLayer(dst, Paint());
    for (int i = 0; i < n; i++) {
      canvas.drawImageRect(
        img,
        src,
        dst,
        Paint()
          ..filterQuality = q
          ..blendMode = BlendMode.plus
          ..imageFilter = ui.ImageFilter.compose(
            outer: ui.ColorFilter.matrix(LooksMath.curveRiseMatrix(luts, i)),
            inner: ui.ColorFilter.matrix(LooksMath.curveRampMatrix(i, n)),
          ),
      );
    }
    canvas.drawImageRect(
        img,
        src,
        dst,
        Paint()
          ..filterQuality = q
          ..blendMode = BlendMode.dstIn);
    canvas.restore();
    canvas.restore();
  }

  /// Colour keep: black & white underneath, the original on top through a
  /// mask (product of two clamped linear weights = a wedge of hues).
  void _paintKeep(Canvas canvas, ui.Image img, Rect src, Rect dst, FilterQuality q) {
    final (wa, wb) = LooksMath.keepWeights(_rgb(0), _v(0, 28), _v(1, 35));
    canvas.save();
    canvas.clipRect(dst);
    canvas.saveLayer(dst, Paint());
    canvas.drawImageRect(
        img,
        src,
        dst,
        Paint()
          ..filterQuality = q
          ..colorFilter = ui.ColorFilter.matrix(LooksMath.keepGreyMatrix(_v(3, 1))));
    canvas.saveLayer(dst, Paint());
    canvas.drawImageRect(
        img,
        src,
        dst,
        Paint()
          ..filterQuality = q
          ..colorFilter = ui.ColorFilter.matrix(LooksMath.keepColorMatrix(wa, _v(2, 15))));
    canvas.drawImageRect(
        img,
        src,
        dst,
        Paint()
          ..filterQuality = q
          ..blendMode = BlendMode.dstIn
          ..colorFilter = ui.ColorFilter.matrix(LooksMath.keepAlphaMatrix(wb)));
    canvas.restore();
    canvas.drawImageRect(
        img,
        src,
        dst,
        Paint()
          ..filterQuality = q
          ..blendMode = BlendMode.dstIn);
    canvas.restore();
    canvas.restore();
  }

  /// CRT: red / blue pulled apart sideways, dark scan lines and a soft bright
  /// bar rolling down — all only on the picture's own pixels.
  void _paintScan(Canvas canvas, ui.Image img, Rect src, Rect dst, FilterQuality q) {
    final lines = (_v(0, 35) / 100).clamp(0.0, 1.0).toDouble();
    final pitch = math.max(2.0, _v(1, 4));
    final split = (_v(2, 20) / 100).clamp(0.0, 1.0).toDouble() * dst.width * 0.006;
    final roll = (_v(3, 30) / 100).clamp(0.0, 1.0).toDouble();
    final speed = _v(4, 1);
    canvas.save();
    canvas.clipRect(dst.inflate(split + 1));
    canvas.saveLayer(dst.inflate(split + 1), Paint());
    if (split > 0.05) {
      for (int ch = 0; ch < 3; ch++) {
        drawChannelPlus(canvas, img, src, dst.shift(Offset((ch - 1) * split, 0)), dst.inflate(split + 1), ch, q); // v4-fix
      }
    } else {
      canvas.drawImageRect(img, src, dst, Paint()..filterQuality = q);
    }
    if (lines > 0.001) {
      final dark = Color.fromRGBO(0, 0, 0, lines * 0.85);
      canvas.drawRect(
        dst,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = ui.Gradient.linear(
            Offset(0, dst.top),
            Offset(0, dst.top + pitch),
            [dark, const Color(0x00000000), dark],
            const [0.0, 0.5, 1.0],
            TileMode.repeated,
          ),
      );
    }
    if (roll > 0.001) {
      final band = dst.height * 0.16;
      final phase = (_time * speed * 0.22) % 1.0;
      final y = dst.top - band + phase * (dst.height + 2 * band);
      final r = Rect.fromLTWH(dst.left, y, dst.width, band);
      canvas.drawRect(
        r,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = ui.Gradient.linear(
            r.topLeft,
            r.bottomLeft,
            [const Color(0x00FFFFFF), Color.fromRGBO(255, 255, 255, roll * 0.22), const Color(0x00FFFFFF)],
            const [0.0, 0.6, 1.0],
          ),
      );
      // A thin dark tear just under the bar.
      canvas.drawRect(
        Rect.fromLTWH(dst.left, y + band, dst.width, math.max(1.0, band * 0.06)),
        Paint()
          ..blendMode = BlendMode.srcATop
          ..color = Color.fromRGBO(0, 0, 0, roll * 0.3),
      );
    }
    canvas.restore();
    canvas.restore();
  }

  static ui.Image _halftoneTile() {
    final cached = _tile;
    if (cached != null) return cached;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    const s = _tileSize + 0.0;
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, s, s),
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(s / 2, s / 2),
          s / 2 * 1.41421356,
          const [Color(0xFF000000), Color(0xFF808080)],
        ),
    );
    final pic = rec.endRecording();
    final img = pic.toImageSync(_tileSize, _tileSize);
    pic.dispose();
    return _tile = img;
  }

  /// Halftone: half the luminance plus half a repeating dot gradient, cut at
  /// mid grey → dots that grow where the picture is dark; then ink / paper.
  void _paintHalftone(Canvas canvas, ui.Image img, Rect src, Rect dst, FilterQuality q) {
    final cell = math.max(2.0, _v(0, 10));
    final ang = _v(1, 45) * math.pi / 180;
    final amount = _v(3, 1).clamp(0.0, 1.0).toDouble();
    final k = cell / _tileSize;
    final cs = math.cos(ang) * k, sn = math.sin(ang) * k;
    final c = dst.center;
    final shader = ui.ImageShader(
      _halftoneTile(),
      TileMode.repeated,
      TileMode.repeated,
      Float64List.fromList([cs, sn, 0, 0, -sn, cs, 0, 0, 0, 0, 1, 0, c.dx, c.dy, 0, 1]),
      filterQuality: FilterQuality.medium,
    );
    canvas.save();
    canvas.clipRect(dst);
    canvas.saveLayer(dst, Paint());
    canvas.drawImageRect(img, src, dst, Paint()..filterQuality = q);
    canvas.saveLayer(dst, Paint()..color = Color.fromRGBO(0, 0, 0, amount));
    canvas.saveLayer(dst, Paint()..colorFilter = ui.ColorFilter.matrix(FxColor.duotone(_rgb(0), _rgb(1), 1)));
    canvas.saveLayer(dst, Paint()..colorFilter = ui.ColorFilter.matrix(LooksMath.halftoneCutMatrix(_v(2, 70), cell)));
    canvas.drawImageRect(
        img,
        src,
        dst,
        Paint()
          ..filterQuality = q
          ..colorFilter = ui.ColorFilter.matrix(LooksMath.halftoneLumaMatrix()));
    canvas.drawRect(
        dst,
        Paint()
          ..shader = shader
          ..blendMode = BlendMode.plus);
    canvas.restore();
    canvas.restore();
    canvas.restore();
    canvas.drawImageRect(
        img,
        src,
        dst,
        Paint()
          ..filterQuality = q
          ..blendMode = BlendMode.dstIn);
    canvas.restore();
    canvas.restore();
  }

  /// [color] along the picture's inner edge on the side the picture is
  /// shifted away from: the colour fills the box, the picture moved by
  /// [shift] (blurred by [sigma]) is cut out of it, and what is left lands
  /// only on the picture's own pixels. Call inside a layer holding the picture.
  void _innerEdge(Canvas canvas, ui.Image img, Rect src, Rect dst, Color color, Offset shift, double sigma) {
    canvas.saveLayer(dst, Paint()..blendMode = BlendMode.srcATop);
    canvas.drawRect(dst, Paint()..color = color);
    final cut = Paint()..blendMode = BlendMode.dstOut;
    if (sigma > 0.05) cut.imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.decal);
    canvas.drawImageRect(img, src, dst.shift(shift), cut);
    canvas.restore();
  }
}

// ------------------------------------------------------------ dust & scratches

/// Film damage that changes once per film [frame]: dust specks (mostly dark,
/// some light), curled hairs and thin vertical scratches that stay in their
/// track for a few frames. Deterministic from the frame number and [seed].
class FilmDamagePainter extends CustomPainter {
  final int frame;
  final double dust, hairs, scratches;
  final Color color;
  final int seed;

  FilmDamagePainter({
    required this.frame,
    required this.dust,
    required this.hairs,
    required this.scratches,
    required this.color,
    required this.seed,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height, ms = math.min(w, h);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final light = Paint()..color = color.withValues(alpha: 0.75);
    final dark = Paint()..color = const Color(0x99141110);

    final n = (dust * 0.5).round();
    for (int i = 0; i < n; i++) {
      double r(int k) => hash01(seed * 31 + frame * 7919 + i * 131, k);
      final big = r(2) < 0.06;
      final rad = ms * (big ? 0.004 + 0.006 * r(3) : 0.0008 + 0.0022 * r(3));
      canvas.drawOval(
        Rect.fromCenter(center: Offset(r(0) * w, r(1) * h), width: rad * 2 * (0.6 + 0.8 * r(4)), height: rad * 2),
        r(5) < 0.65 ? dark : light,
      );
    }

    final hn = hairs / 100 * 2.4;
    final hairCount = hn.floor() + (hash01(frame, seed + 50) < hn - hn.floor() ? 1 : 0);
    if (hairCount > 0) {
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.max(1.0, ms * 0.0012)
        ..color = const Color(0xB3141110);
      for (int i = 0; i < hairCount; i++) {
        double r(int k) => hash01(seed * 17 + frame * 104729 + i * 977, k + 20);
        final a = r(2) * math.pi * 2;
        final len = ms * (0.03 + 0.08 * r(3));
        final p0 = Offset(r(0) * w, r(1) * h);
        final p2 = p0 + Offset(math.cos(a), math.sin(a)) * len;
        final bend = (r(4) - 0.5) * len * 0.9;
        final mid = (p0 + p2) / 2 + Offset(-math.sin(a), math.cos(a)) * bend;
        canvas.drawPath(
          Path()
            ..moveTo(p0.dx, p0.dy)
            ..quadraticBezierTo(mid.dx, mid.dy, p2.dx, p2.dy),
          pen,
        );
      }
    }

    if (scratches > 0.05) {
      final slow = frame ~/ 9; // a scratch keeps its track for about nine film frames
      final pen = Paint()
        ..strokeWidth = math.max(1.0, ms * 0.0011)
        ..color = color.withValues(alpha: 0.38);
      for (int t = 0; t < 3; t++) {
        if (hash01(slow * 13 + t, seed + 70) > scratches / 100 * 0.85) continue;
        if (hash01(frame * 17 + t, seed + 71) < 0.25) continue; // flickers
        final x = (hash01(slow * 29 + t, seed + 72) + (hash01(frame + t * 5, seed + 73) - 0.5) * 0.004) * w;
        final y0 = hash01(frame * 3 + t, seed + 74) < 0.6 ? 0.0 : h * 0.5 * hash01(frame * 5 + t, seed + 75);
        final y1 = hash01(frame * 7 + t, seed + 76) < 0.6 ? h : h * (0.5 + 0.5 * hash01(frame * 11 + t, seed + 77));
        canvas.drawLine(Offset(x, y0), Offset(x + (hash01(slow + t, seed + 78) - 0.5) * ms * 0.004, y1), pen);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant FilmDamagePainter o) =>
      o.frame != frame || o.dust != dust || o.hairs != hairs || o.scratches != scratches || o.color != color || o.seed != seed;
}

// ----------------------------------------------------------------- burnt edges

/// The burnt outline ([LooksMath.burntOutline]) as a closed path.
Path burntPath(List<double> outline) {
  final path = Path();
  for (int i = 0; i + 1 < outline.length; i += 2) {
    if (i == 0) {
      path.moveTo(outline[i], outline[i + 1]);
    } else {
      path.lineTo(outline[i], outline[i + 1]);
    }
  }
  return path..close();
}

/// Cuts the layer to its burnt outline. [sig] identifies the outline.
class BurntClipper extends CustomClipper<Path> {
  final List<double> outline;
  final int sig;
  BurntClipper(this.outline, this.sig);

  @override
  Path getClip(Size size) => burntPath(outline);

  @override
  bool shouldReclip(covariant BurntClipper old) => old.sig != sig;
}

/// Scorch along the burnt outline: a wide brown stain, a darker band and a
/// thin charred rim, all inside the outline.
class BurntEdgePainter extends CustomPainter {
  final List<double> outline;
  final int sig;
  final double depth;
  final double char;
  final Color color;
  BurntEdgePainter(this.outline, this.sig, this.depth, this.char, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (char <= 0.001 || depth <= 0.01) return;
    final path = burntPath(outline);
    canvas.save();
    canvas.clipPath(path);
    Paint stroke(double width, Color c, double blur) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width
      ..color = c
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(0.5, blur));
    canvas.drawPath(path, stroke(depth * 2.6, color.withValues(alpha: 0.55 * char), depth * 0.9));
    canvas.drawPath(
        path, stroke(depth * 1.1, Color.lerp(color, const Color(0xFF000000), 0.6)!.withValues(alpha: 0.8 * char), depth * 0.35));
    canvas.drawPath(path, stroke(math.max(1.5, depth * 0.22), const Color(0xFF0C0806).withValues(alpha: 0.9 * char), depth * 0.06));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant BurntEdgePainter old) =>
      old.sig != sig || old.depth != depth || old.char != char || old.color != color;
}
