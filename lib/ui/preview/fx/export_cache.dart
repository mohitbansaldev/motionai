import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../../core/engine/precomp.dart';
import '../../../core/model/layer.dart';
import '../../../core/model/project.dart';
import 'layer_cache.dart';
import 'offscreen.dart';

/// win-51: a big nested comp that looks the same frame after frame is drawn
/// once during an export and its picture reused, instead of rendering every
/// one of its layers again for each frame.
class ExportFreeze extends SingleChildRenderObjectWidget {
  /// Switched on by the export (every picture is loaded before its frame).
  static bool enabled = false;

  /// The render object the export takes its pictures of. Sizes on the video are
  /// measured up to here (win-56: before, the size of the app window counted too).
  static RenderObject? root;

  /// Comps with fewer layers are cheap enough to draw.
  static const minLayers = 12;

  /// How the comp looks now; null = moves all the time, never kept.
  final int? look;
  const ExportFreeze({super.key, required this.look, super.child});

  /// Fingerprint of [c] at its time [t]: null with video, grain or anything
  /// else that changes with time by itself.
  static int? lookOf(Project p, Composition c, double t, [int depth = 0]) {
    if (depth > kMaxPrecompDepth) return null;
    var h = Object.hash(c.id, c.width, c.height);
    for (final i in Precomp.evaluateCached(c, t)) {
      for (final x in [i, ?i.matte]) {
        final l = x.layer;
        if (l.adjustment && l.effects.any((e) => e.enabled && !LayerSig.paramDriven.contains(e.type))) return null;
        final int? own;
        if (l.type == LayerType.comp) {
          if (l.effects.any((e) => e.enabled) || l.masks.isNotEmpty) return null;
          final child = Precomp.childOf(p, l);
          final ct = child == null ? null : Precomp.childTime(l, child, t);
          own = child == null || ct == null ? 0 : lookOf(p, child, ct, depth + 1);
        } else if (l.type == LayerType.video || l.effects.any((e) => e.enabled && !LayerSig.paramDriven.contains(e.type))) {
          own = null;
        } else {
          own = LayerSig.content(p, l, t, draft: false, playing: false);
        }
        if (own == null) return null;
        h = Object.hash(h, own, x.opacity, Object.hashAll(x.matrix.storage), x.vx, x.vy, x.dofBlur, x.fog, x.matteInverse);
      }
    }
    return h;
  }

  @override
  RenderExportFreeze createRenderObject(BuildContext context) => RenderExportFreeze()..look = look;

  @override
  void updateRenderObject(BuildContext context, RenderExportFreeze renderObject) => renderObject.look = look;
}

class RenderExportFreeze extends RenderProxyBox {
  /// Pictures reused so far (tests).
  static int reused = 0;

  int? _look;
  int _same = 0; // frames the look has not changed
  int? _imageLook;
  ui.Image? _image;
  final LayerHandle<OffsetLayer> _holder = LayerHandle<OffsetLayer>(OffsetLayer());

  set look(int? v) {
    _same = v != null && v == _look ? _same + 1 : 0;
    _look = v;
    if (v == null || v != _imageLook) _drop();
    markNeedsPaint();
  }

  void _drop() {
    _image?.dispose();
    _image = null;
    _imageLook = null;
  }

  @override
  bool get isRepaintBoundary => true;

  @override
  void dispose() {
    _drop();
    _holder.layer = null;
    super.dispose();
  }

  /// Export pictures are taken at this many pixels per logical pixel.
  static const exportPixelRatio = 4.0;

  /// Video pixels per comp pixel right now, through every parent.
  double get _onScreen => outputScale(this);

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final ratio = snapshotRatio(size, 3000);
    if (_look != null && _same >= 2 && ExportFreeze.enabled && _onScreen > ratio * 1.05) {
      // Closer than the kept picture is sharp: draw the real layers.
      _drop();
      context.paintChild(child, offset);
      return;
    }
    if (_image == null && _look != null && _same >= 2 && ExportFreeze.enabled && texturesIn(child).isEmpty) {
      _image = paintChildToImage(_holder.layer!, child, size, ratio);
      _imageLook = _look;
    }
    final img = _image;
    if (img == null) {
      context.paintChild(child, offset);
      return;
    }
    reused++;
    context.canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), offset & size,
        Paint()..filterQuality = FilterQuality.medium);
  }
}

/// Picture pixels per logical pixel of [box] in the finished video.
double outputScale(RenderBox box) {
  final root = ExportFreeze.root;
  final to = root != null && root.attached && _isUnder(box, root) ? root : null;
  return LayerSig.screenScale(box.getTransformTo(to), box.size.width, box.size.height) * RenderExportFreeze.exportPixelRatio;
}

bool _isUnder(RenderObject o, RenderObject root) {
  for (RenderObject? x = o; x != null; x = x.parent) {
    if (identical(x, root)) return true;
  }
  return false;
}

/// win-56: what the layer content under an effect looks like now (a
/// [LayerSig] fingerprint, null = changes every frame). Snapshot effects below
/// it keep their picture while the fingerprint stays the same.
class SnapshotScope extends InheritedWidget {
  final int? look;
  const SnapshotScope({super.key, required this.look, required super.child});

  static int? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SnapshotScope>()?.look;

  @override
  bool updateShouldNotify(SnapshotScope old) => old.look != look;
}

/// win-56: the picture of a snapshot effect, for the full-quality renders.
///
/// An effect drawn in many passes (curves: 9 filtered copies) used to be drawn
/// straight onto the frame. The renderer then made a temporary picture of the
/// WHOLE layer for every pass, at its size in the video: a photo zoomed to
/// 850 % needed ~9 × 14000 × 9000 px per frame (8 GB and more). Now the passes
/// are drawn once into a picture no larger than the snapshot itself
/// (at most 3000 px), and that one picture is drawn on the frame. While
/// nothing in the layer changes the picture is kept for the next frames too.
class EffectPicture {
  /// Pictures made / used again (tests).
  static int made = 0, reused = 0;

  ui.Image? _image;
  int? _look, _last;
  double _ratio = 0;
  int _same = 0;

  void dispose() {
    _image?.dispose();
    _image = null;
    _look = null;
  }

  /// The kept picture for [look], or null when it must be drawn.
  ui.Image? kept(int? look, double ratio) {
    final l = ExportFreeze.enabled ? look : null;
    _same = l != null && l == _last ? _same + 1 : 0;
    _last = l;
    if (_image != null && l != null && l == _look && ratio == _ratio) {
      reused++;
      return _image;
    }
    dispose();
    return null;
  }

  /// Whether the passes should go through a picture of their own: the layer is
  /// larger in the video than its snapshot, or it stands still.
  bool worth(double onVideo, double ratio) => onVideo > ratio || (_last != null && _same >= 2);

  /// Draws [passes] (in a box of [size] at 0,0) into a picture as large as
  /// [raw], which is disposed.
  ui.Image make(ui.Image raw, Size size, double ratio, void Function(Canvas canvas, Rect dst) passes) {
    dispose();
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.scale(raw.width / math.max(1e-6, size.width), raw.height / math.max(1e-6, size.height));
    passes(canvas, Offset.zero & size);
    final pic = rec.endRecording();
    final out = pic.toImageSync(raw.width, raw.height);
    pic.dispose();
    raw.dispose();
    made++;
    _image = out;
    _ratio = ratio;
    _look = _same >= 2 ? _last : null; // pictures of the first frames may still be loading
    return out;
  }
}
