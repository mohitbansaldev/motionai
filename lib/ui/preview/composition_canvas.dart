import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/engine/evaluator.dart';
import '../../core/model/layer.dart';
import '../../core/model/project.dart';
import '../../state/video_pool.dart';
import 'fx/offscreen.dart';
import 'fx/datahud_fx.dart'; // V3-C
import 'fx/export_cache.dart'; // win-56
import 'fx/layer_cache.dart' show LayerSig; // win-56
import 'layer_view.dart';
import 'precomp_view.dart'; // PRECOMP (Agent L)

/// Draws a whole composition at one moment, at composition pixel size.
/// Used by the live preview and by export (with exact [videoFrames]).
class CompositionCanvas extends StatelessWidget {
  final Project project;
  final double time;
  final VideoPool? videos;
  final Map<String, ui.Image>? videoFrames;
  final List<RenderItem>? items;
  final Widget? overlay;

  const CompositionCanvas({
    super.key,
    required this.project,
    required this.time,
    this.videos,
    this.videoFrames,
    this.items,
    this.overlay,
    this.draft = false,
    this.playing = false,
    this.comp, // PRECOMP (Agent L)
    this.nested = false, // PRECOMP (Agent L)
    this.previewScale, // PERF (Agent O)
  });

  /// Live editor preview only: screen pixels per composition pixel (view
  /// scale × device pixel ratio × preview quality). Enables image caching of
  /// static 3D layers and on-screen-size photo decoding (see [LayerView]).
  final double? previewScale; // PERF (Agent O)

  // PRECOMP (Agent L) >>>
  /// The composition to draw (default: the project's main comp).
  final Composition? comp;

  /// Drawn inside a comp layer: no background (precomps are transparent).
  final bool nested;
  // <<< PRECOMP (Agent L)

  /// Live editor preview: decode images at screen size, cache each layer's
  /// pixels so camera moves only re-composite, and lighten depth blur.
  /// Export and Director renders keep full quality.
  final bool draft;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final comp = this.comp ?? project.main; // PRECOMP (Agent L)
    final list = items ?? Evaluator.evaluate(comp, time);
    final children = <Widget>[
      if (!nested) Positioned.fill(child: ColoredBox(color: Color(comp.background))), // PRECOMP (Agent L): precomps are transparent
    ];
    for (int i = 0; i < list.length; i++) {
      final item = list[i];
      // V2-D >>> adjustment layer: its effects act on everything painted so far
      if (item.layer.adjustment) {
        if (children.isNotEmpty) {
          final below = Stack(clipBehavior: Clip.none, children: List.of(children));
          children
            ..clear()
            ..add(Positioned.fill(
                key: ValueKey('${item.layer.id}#adjust'),
                child: _layerView(item, null).buildAdjustment(below, comp.width, comp.height)));
        }
        continue;
      }
      // <<< V2-D
      // V3-C >>> blend modes (screen / add / multiply / lighten …) over everything below
      final blend = item.matte == null ? LayerBlend.of(item.layer.blendMode) : null;
      if (blend != null && children.isNotEmpty) {
        final below = Stack(clipBehavior: Clip.none, children: List.of(children));
        children
          ..clear()
          ..add(Positioned.fill(
              key: ValueKey('${item.layer.id}#blend'),
              child: BlendComposite(
                  mode: blend,
                  resolution: draft ? 0.5 : 1.0,
                  region: paintRegion(item, comp.width, comp.height), // win-50
                  below: below,
                  top: Stack(clipBehavior: Clip.none, children: [_view(item, ValueKey(item.layer.id))]))));
        continue;
      }
      // <<< V3-C
      final matte = item.matte;
      if (matte == null) {
        children.add(_view(item, ValueKey(item.layer.id)));
        continue;
      }
      // Track matte: the layer shows only inside/outside the matte layer's
      // pixels. Neighbours in paint order that use the same matte share one
      // compositor, so the matte is rendered once (e.g. scanner targets).
      final group = [item];
      while (i + 1 < list.length) {
        final next = list[i + 1];
        if (next.matte?.layer.id != matte.layer.id || next.matteInverse != item.matteInverse) break;
        group.add(next);
        i++;
      }
      // win-56: a plain upright box needs no picture of the matte: just a clip.
      final box = boxMatte(matte);
      if (box != null) {
        children.add(Positioned.fill(
          key: ValueKey('${item.layer.id}#matte'),
          child: ClipPath(
            clipper: _BoxClip(box, item.matteInverse),
            clipBehavior: Clip.antiAlias,
            child: Stack(clipBehavior: Clip.none, children: [for (final g in group) _view(g, ValueKey(g.layer.id))]),
          ),
        ));
        continue;
      }
      children.add(Positioned.fill(
        key: ValueKey('${item.layer.id}#matte'),
        child: MatteComposite(
          inverse: item.matteInverse,
          resolution: draft ? 0.5 : 1.0,
          region: paintRegion(matte, comp.width, comp.height), // win-50
          look: draft || !ExportFreeze.enabled ? null : _matteLook(matte), // win-56
          matte: Stack(clipBehavior: Clip.none, children: [_view(matte, null, asMatte: true)]),
          content: Stack(clipBehavior: Clip.none, children: [for (final g in group) _view(g, ValueKey(g.layer.id))]),
        ),
      ));
    }
    if (overlay != null) children.add(Positioned.fill(child: IgnorePointer(child: overlay!)));
    final stack = PrecompScope.stackOf(context); // PRECOMP (Agent L)
    final Widget canvas = PrecompScope(stack: [...stack, comp.id], child: SizedBox(
      width: comp.width,
      height: comp.height,
      child: ClipRect(
        child: Stack(clipBehavior: Clip.hardEdge, children: children),
      ),
    )); // PRECOMP (Agent L): PrecompScope
    // PERF (Agent O): the live preview repaints every frame; keep that from
    // repainting the editor around it (draft only: export is unchanged).
    return draft ? RepaintBoundary(child: canvas) : canvas;
  }

  int? _matteLook(RenderItem m) {
    if (m.vx != 0 || m.vy != 0) return null;
    if (m.layer.effects.any((e) => e.enabled && !LayerSig.paramDriven.contains(e.type))) return null;
    final own = LayerSig.content(project, m.layer, time, draft: false, playing: false, asMatte: true);
    return own == null ? null : Object.hash(own, m.opacity, Object.hashAll(m.matrix.storage), m.dofBlur);
  }

  /// win-56: where [m] is one solid, upright, sharp box (comp px); else null.
  static Rect? boxMatte(RenderItem m) {
    final l = m.layer;
    final solid = switch (l.type) {
      LayerType.solid => (l.color >> 24) & 0xFF == 0xFF,
      LayerType.shape => l.shape != null && l.shape!.kind == 'rect' && l.shape!.corner <= 0 && l.shape!.strokeWidth <= 0 && l.shape!.fill2 == 0 && (l.shape!.fill >> 24) & 0xFF == 0xFF && !(l.props[Props.trim]?.isAnimated ?? false),
      _ => false,
    };
    if (!solid || m.opacity < 0.999 || m.dofBlur > 0.3 || m.vx != 0 || m.vy != 0 || m.crop != null || m.fog > 0) return null;
    if (l.masks.isNotEmpty || l.effects.any((e) => e.enabled)) return null;
    final s = m.matrix.storage;
    bool zero(int i) => s[i].abs() < 1e-9;
    if (!zero(1) || !zero(4) || !zero(3) || !zero(7) || (s[15] - 1).abs() > 1e-9) return null;
    return Rect.fromPoints(Offset(s[12], s[13]), Offset(s[0] * l.width + s[12], s[5] * l.height + s[13]));
  }

  /// Effects that only change pixels inside the layer's own box.
  static const _inBox = {'color', 'tint', 'mono', 'duotone', 'grain', 'paper', 'grunge', 'vignette', 'gradient', 'flash'};

  /// win-50: the part of a [w]×[h] comp that [i] can paint in, on even pixels;
  /// null when unknown (text, strokes, blurs… can reach past the box).
  static Rect? paintRegion(RenderItem i, double w, double h) {
    final l = i.layer;
    final ok = switch (l.type) {
      LayerType.image || LayerType.solid || LayerType.video || LayerType.comp => true,
      LayerType.shape => l.shape != null && l.shape!.strokeWidth <= 0 && l.shape!.kind == 'rect',
      _ => false,
    };
    if (!ok || l.geo != null || i.dofBlur > 0.3 || i.vx != 0 || i.vy != 0) return null;
    if (l.effects.any((e) => e.enabled && !_inBox.contains(e.type))) return null;
    var x0 = double.infinity, y0 = double.infinity, x1 = -double.infinity, y1 = -double.infinity;
    for (final p in i.corners()) {
      if (!p.x.isFinite || !p.y.isFinite) return null;
      x0 = math.min(x0, p.x);
      y0 = math.min(y0, p.y);
      x1 = math.max(x1, p.x);
      y1 = math.max(y1, p.y);
    }
    double lo(double v, double max) => ((v - 2) / 2).floor().clamp(0, (max / 2).floor()) * 2.0;
    double hi(double v, double max) => math.min(max, ((v + 2) / 2).ceil().clamp(0, (max / 2).ceil()) * 2.0);
    return Rect.fromLTRB(lo(x0, w), lo(y0, h), hi(x1, w), hi(y1, h));
  }

  Widget _view(RenderItem item, Key? key, {bool asMatte = false}) => _layerView(item, key, asMatte: asMatte); // V2-D

  LayerView _layerView(RenderItem item, Key? key, {bool asMatte = false}) => LayerView(
        key: key,
        item: item,
        project: project,
        videos: videos,
        time: time,
        videoFrames: videoFrames,
        draft: draft,
        playing: playing,
        asMatte: asMatte,
        previewScale: previewScale, // PERF (Agent O)
      );
}

class _BoxClip extends CustomClipper<Path> {
  final Rect box;
  final bool inverse;
  const _BoxClip(this.box, this.inverse);

  @override
  Path getClip(Size size) => inverse
      ? (Path()
        ..fillType = PathFillType.evenOdd
        ..addRect((Offset.zero & size).inflate(4))
        ..addRect(box))
      : (Path()..addRect(box));

  @override
  bool shouldReclip(_BoxClip old) => old.box != box || old.inverse != inverse;
}
