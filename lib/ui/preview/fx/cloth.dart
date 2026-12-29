// win-52: waving cloth. One small cloth model used by the "Waving Flag"
// effect (any picture) and by the flag fills of the geo maps.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../../core/presets/flags.dart';
import 'offscreen.dart';

/// How the cloth moves. [wave] 0..100 height of the folds, [folds] how many
/// across the cloth, [speed] 1 = normal wind, [light] 0..100 fold shading.
class ClothWind {
  final double wave, folds, speed, light;

  /// Left edge tied to a pole: the folds grow away from it.
  final bool pole;
  const ClothWind({this.wave = 45, this.folds = 3, this.speed = 1, this.light = 60, this.pole = false});
}

class Cloth {
  Cloth._();

  // Travelling folds: [folds multiplier, slant, height, speed, phase].
  static const _w = [
    [1.0, 0.34, 1.0, 1.0, 0.0],
    [1.62, 0.2, 0.36, 1.27, 1.9],
    [2.7, 0.52, 0.12, 1.7, 4.1],
    [0.43, 0.42, 0.6, 0.62, 2.6],
  ];

  /// Height of the cloth at [u], [v] (0..1) and its slopes: (z, dz/du, dz/dv).
  static (double, double, double) at(double u, double v, double t, ClothWind c) {
    var z = 0.0, du = 0.0, dv = 0.0;
    for (final w in _w) {
      final k = 2 * math.pi * c.folds * w[0];
      final a = k * (u + v * w[1]) - 2 * math.pi * 0.55 * c.speed * w[3] * t + w[4];
      z += w[2] * math.sin(a);
      final d = w[2] * k * math.cos(a);
      du += d;
      dv += d * w[1];
    }
    if (c.pole) {
      final g = math.sqrt(u.clamp(0.0, 1.0)), dg = 0.5 / math.max(0.08, g);
      return (z * g, du * g + z * dg, dv * g);
    }
    return (z, du, dv);
  }

  /// Draws [img] as waving cloth into [r].
  static void paint(Canvas canvas, ui.Image img, Rect r, double t, ClothWind c, {bool draft = false, double opacity = 1}) {
    if (r.width < 1 || r.height < 1) return;
    final cols = draft ? 44 : 80, rows = draft ? 14 : 28;
    final n = (cols + 1) * (rows + 1);
    final pos = Float32List(n * 2), tex = Float32List(n * 2);
    final shade = Int32List(n), shine = Int32List(n);
    final amp = c.wave / 100 * 0.055 * math.min(r.width / math.max(1.0, c.folds) * 1.6, r.height * 1.2);
    final light = c.light / 100;
    final a = (opacity.clamp(0.0, 1.0) * 255).round();
    final norm = 1 / (2 * math.pi * math.max(0.2, c.folds) * 1.5);
    var hot = false;
    for (int j = 0, i = 0; j <= rows; j++) {
      final v = j / rows;
      for (int k = 0; k <= cols; k++, i++) {
        final u = k / cols;
        final (z, du, dv) = at(u, v, t, c);
        pos[i * 2] = r.left + u * r.width + z * amp * 0.45;
        pos[i * 2 + 1] = r.top + v * r.height + z * amp;
        tex[i * 2] = u * img.width;
        tex[i * 2 + 1] = v * img.height;
        // Light from the upper left: folds that face it shine, the others sink.
        final s = (-(du * 0.9 + dv * 0.25) * norm).clamp(-1.0, 1.0) * math.min(1.0, c.wave / 25);
        final dark = (1 - light * (0.12 + (s < 0 ? 0.6 * s * s / (0.35 + s.abs()) : 0.0))).clamp(0.0, 1.0);
        final m = (dark * 255).round();
        shade[i] = (a << 24) | (m << 16) | (m << 8) | m;
        final h = (s > 0.25 ? (s - 0.25) * 0.42 * light : 0.0) * 255 * opacity;
        if (h > 1) hot = true;
        final hi = h.round().clamp(0, 255);
        shine[i] = 0xFF000000 | (hi << 16) | (hi << 8) | hi;
      }
    }
    final idx = _index(cols, rows);
    final paint = Paint()
      ..shader = ui.ImageShader(img, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage,
          filterQuality: draft ? FilterQuality.low : FilterQuality.medium);
    void draw(Int32List colors, BlendMode blend) {
      final v = ui.Vertices.raw(ui.VertexMode.triangles, pos, textureCoordinates: tex, colors: colors, indices: idx);
      canvas.drawVertices(v, BlendMode.modulate, paint..blendMode = blend);
      v.dispose();
    }

    draw(shade, BlendMode.srcOver);
    if (hot) draw(shine, BlendMode.plus);
  }

  static final Map<int, Uint16List> _idx = {};
  static Uint16List _index(int cols, int rows) => _idx.putIfAbsent(cols * 1000 + rows, () {
        final out = Uint16List(cols * rows * 6);
        var k = 0;
        for (int r = 0; r < rows; r++) {
          for (int c = 0; c < cols; c++) {
            final a = r * (cols + 1) + c, b = a + cols + 1;
            for (final x in [a, a + 1, b, a + 1, b + 1, b]) {
              out[k++] = x;
            }
          }
        }
        return out;
      });

  static final Map<String, ui.Image> _flags = {};

  /// A drawn flag as a woven cloth picture (kept: there are few of them).
  static ui.Image flag(FlagDesign f) => _flags.putIfAbsent(f.code, () {
        const w = 1536.0, h = 960.0;
        final rec = ui.PictureRecorder();
        final c = Canvas(rec);
        c.save();
        c.scale(w / 100, h / 100);
        for (final part in f.parts) {
          final path = Path();
          for (final ring in part.rings) {
            if (ring.length < 6) continue;
            path.moveTo(ring[0], ring[1]);
            for (int i = 2; i + 1 < ring.length; i += 2) {
              path.lineTo(ring[i], ring[i + 1]);
            }
            path.close();
          }
          final hex = part.color.replaceFirst('#', '');
          c.drawPath(path, Paint()..color = Color(int.parse(hex.length == 6 ? 'FF$hex' : hex, radix: 16)));
        }
        c.restore();
        // Dyed cotton, not a screen colour: a little dust, stains, weave, seams.
        final rnd = math.Random(f.code.hashCode & 0xFFFF);
        c.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0x1F8A7A5C));
        for (int i = 0; i < 26; i++) {
          final o = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
          final rad = 60 + rnd.nextDouble() * 260;
          final col = rnd.nextBool() ? const Color(0x0C000000) : const Color(0x0CFFF3DC);
          c.drawCircle(o, rad, Paint()..shader = ui.Gradient.radial(o, rad, [col, col.withValues(alpha: 0)]));
        }
        final thread = Paint()..strokeWidth = 1;
        for (double y = 0; y < h; y += 3) {
          c.drawLine(Offset(0, y), Offset(w, y), thread..color = Color.fromRGBO(0, 0, 0, 0.05 + rnd.nextDouble() * 0.09));
        }
        for (double x = 0; x < w; x += 3) {
          c.drawLine(Offset(x, 0), Offset(x, h), thread..color = Color.fromRGBO(255, 255, 255, 0.02 + rnd.nextDouble() * 0.06));
        }
        final pic = rec.endRecording();
        final img = pic.toImageSync(w.toInt(), h.toInt());
        pic.dispose();
        return img;
      });
}

/// The "Waving Flag" effect: its child (picture, text, solid…) becomes cloth.
class ClothWave extends SingleChildRenderObjectWidget {
  final ClothWind wind;
  final double time, maxSide;
  final bool draft;
  const ClothWave({super.key, required this.wind, required this.time, this.maxSide = 2560, this.draft = false, super.child});

  @override
  RenderClothWave createRenderObject(BuildContext context) => RenderClothWave(this);

  @override
  void updateRenderObject(BuildContext context, RenderClothWave renderObject) => renderObject.update(this);
}

class RenderClothWave extends RenderProxyBox {
  ClothWave _w;
  RenderClothWave(this._w);
  final LayerHandle<OffsetLayer> _holder = LayerHandle<OffsetLayer>(OffsetLayer());
  ui.Image? _image;

  void update(ClothWave w) {
    _w = w;
    markNeedsPaint();
  }

  @override
  void dispose() {
    _image?.dispose();
    _image = null;
    _holder.layer = null;
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (_w.wind.wave < 0.5 || texturesIn(child).isNotEmpty) {
      context.paintChild(child, offset);
      return;
    }
    final img = paintChildToImage(_holder.layer!, child, size, snapshotRatio(size, _w.maxSide));
    if (img == null) return;
    _image?.dispose();
    _image = img;
    Cloth.paint(context.canvas, img, offset & size, _w.time, _w.wind, draft: _w.draft);
  }
}
