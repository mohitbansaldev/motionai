part of 'doc_transitions.dart';

// v4-trans: more smooth, motivated documentary transitions. Same rules as the
// V2 / V3 types: pure model code (keyframes, masks, effects, helper layers
// tr_<to>_*), every key eased with overlapping curves (no dead holds), motion
// blur where things move fast, one undo step (the `transition` op runs inside
// the atomic dispatcher). New effects: brush_reveal, shape_reveal, cloud_bank
// (lib/ui/preview/fx/v4_trans_painters.dart); everything else reuses existing
// effects.
//
// Not added (duplicates): zoom_through = zoom_blur with cx/cy (crash zoom
// about a point, the incoming settles out of the same point) or push_through
// with point/size (fly through a region of the outgoing shot).

const _v4Dir = TransitionParam('direction', 'string', 'left', 'travel direction', options: ['left', 'right', 'up', 'down']);

// Ease for growing reveals: gentle start, long soft landing.
const _v4Grow = Easing.bezierCurve(0.5, 0, 0.15, 1);

const List<TransitionDef> _v4TransCatalog = [
  TransitionDef('brush_wipe', 'Brush Wipe',
      'art, history, culture, painted / handwritten worlds: 2-6 overlapping painterly brush strokes with rough dry edges sweep the next shot on',
      duration: 1.0, pre: 0.5, sounds: ['swoosh_long'], params: [
        TransitionParam('direction', 'string', 'right', 'way the strokes travel (they alternate like a real brush)',
            options: ['right', 'left', 'up', 'down']),
        TransitionParam('strokes', 'number', 3, 'number of strokes 2-6'),
        TransitionParam('angle', 'number', -8, 'slant of the strokes in degrees (-45..45)'),
        TransitionParam('roughness', 'number', 60, 'rough, dry edges 0-100'),
      ]),
  TransitionDef('bubble_mask', 'Bubble Mask',
      'quotes, dialogue, a witness / speaker taking over: the next shot grows out of a circle or a speech bubble from a point',
      duration: 0.8, pre: 0.4, sounds: ['swoosh_short'], params: [
        TransitionParam('shape', 'string', 'circle', 'mask shape', options: ['circle', 'bubble']),
        TransitionParam('point', 'point', null, '[x, y] screen point it grows from (instead of cx / cy)'),
        TransitionParam('cx', 'number', 50, 'start X % of the frame'),
        TransitionParam('cy', 'number', 50, 'start Y % of the frame'),
        TransitionParam('tail', 'number', 120, 'bubble tail direction in degrees (0 = right, 90 = down)'),
        TransitionParam('rim', 'number', 8, 'rim width px at 1920 wide (0 = none)'),
        TransitionParam('rim_color', 'color', '#FFFFFF', 'rim colour'),
      ]),
  TransitionDef('light_door', 'Light Door',
      'revelations, a year / chapter title, a new era: a vertical slit of light opens in the old shot and swings wide to the next',
      duration: 1.2, pre: 0.45, sounds: ['reverse_cymbal'], params: [
        TransitionParam('x', 'number', 50, 'door position X % of the frame'),
        TransitionParam('color', 'color', '#FFF4E0', 'light colour'),
        TransitionParam('glow', 'number', 80, 'edge glow 0-100'),
      ]),
  TransitionDef('cloud_clear', 'Cloud Clear',
      'map and aerial openings, establishing a place: cloud banks close over the old shot and part to reveal the next while the camera descends',
      duration: 1.6, pre: 0.45, sounds: ['swoosh_long'], params: [
        TransitionParam('split', 'string', 'horizontal', 'how the clouds part', options: ['horizontal', 'vertical']),
        TransitionParam('density', 'number', 70, 'cloud puffs 0-100'),
        TransitionParam('color', 'color', '#F4F6F8', 'cloud colour'),
        TransitionParam('shade', 'color', '#9AA6B4', 'underside colour'),
        TransitionParam('descend', 'number', 1.25, 'how far zoomed in the incoming starts (1 = no descent)'),
      ]),
  TransitionDef('paper_slide_stack', 'Paper Slide Stack',
      'documents, files, case evidence, one report after another: the shot becomes a sheet that slides off a stack with a shadow, the sheet below rises to full frame',
      duration: 1.3, pre: 0.55, sounds: ['paper'], params: [
        TransitionParam('direction', 'string', 'left', 'way the top sheet slides off', options: ['left', 'right', 'up', 'down']),
        TransitionParam('size', 'number', 0.86, 'sheet size as a share of the frame'),
        TransitionParam('paper', 'color', '#EFE8D8', 'sheet border / stack colour'),
        TransitionParam('desk', 'color', '#1C1814', 'desk colour around the stack'),
      ]),
  TransitionDef('camera_whip_3d', '3D Camera Whip',
      'jumping between places, rivals, before / after with energy: both shots swivel in 3D perspective with motion blur and a camera roll',
      duration: 0.55, pre: 0.5, sounds: ['whoosh'], params: [
        _v4Dir,
        TransitionParam('swivel', 'number', 65, 'swivel angle in degrees (10-85)'),
        TransitionParam('tilt', 'number', 6, 'camera roll in degrees'),
      ]),
  TransitionDef('spin_zoom', 'Spin Zoom',
      'energetic montage beats, disorientation, chaos: the shot spins and crashes in, the next spins out of the blur and settles',
      duration: 0.6, pre: 0.5, sounds: ['whoosh'], params: [
        TransitionParam('spin', 'string', 'cw', 'spin direction', options: ['cw', 'ccw']),
        TransitionParam('angle', 'number', 45, 'spin of the outgoing in degrees'),
        TransitionParam('zoom', 'number', 2.5, 'how far it crashes in'),
        TransitionParam('cx', 'number', 50, 'zoom centre X % of the frame'),
        TransitionParam('cy', 'number', 50, 'zoom centre Y % of the frame'),
        TransitionParam('flash', 'bool', false, 'white flash on the cut'),
      ]),
  TransitionDef('seamless_push', 'Seamless Push',
      'calm continuity (map → next region, panorama → detail, two halves of one place): both shots move as ONE strip on one matched ease while the camera creeps in',
      duration: 1.0, pre: 0.5, sounds: ['swoosh_long'], params: [
        _v4Dir,
        TransitionParam('push', 'number', 1.04, 'camera creep-in over the move; the incoming keeps it (1 = none)'),
        TransitionParam('gap', 'number', 0, 'dark seam between the shots px'),
      ]),
  TransitionDef('tv_off_on', 'TV Off / On',
      'archive TV, broadcasts, propaganda, switching channels or eras: the picture collapses to a glowing line and dot like a CRT, the next one switches on',
      duration: 0.9, pre: 0.5, sounds: ['swoosh_reverse'], params: [
        TransitionParam('color', 'color', '#E8F2FF', 'beam colour'),
      ]),
  TransitionDef('match_shape', 'Match Shape',
      'graphic match (face → face, coin → planet, window → screen): a circle / rect region of the old shot travels and resizes into the matching region of the next, which then opens',
      duration: 1.3, pre: 0.6, sounds: ['swoosh_short'], params: [
        TransitionParam('shape', 'string', 'circle', 'region shape', options: ['circle', 'rect']),
        TransitionParam('from_point', 'point', null, '[x, y] of the region in the outgoing shot (default the frame centre)'),
        TransitionParam('from_size', 'size', null, 'region size px: number or [w, h] (default 35% of the height)'),
        TransitionParam('to_point', 'point', null, '[x, y] of the matching region in the incoming shot (default from_point)'),
        TransitionParam('to_size', 'size', null, 'size of the matching region (default from_size)'),
        TransitionParam('dim', 'number', 70, 'darkness around the region 0-100'),
        TransitionParam('feather', 'number', 3, 'region edge softness px'),
      ]),
];

extension _V4TransCtx on _Ctx {
  /// Runs v4-trans transition [type]; false when it is not one.
  bool v4Trans(String type) {
    switch (type) {
      case 'brush_wipe':
        v4BrushWipe();
      case 'bubble_mask':
        v4BubbleMask();
      case 'light_door':
        v4LightDoor();
      case 'cloud_clear':
        v4CloudClear();
      case 'paper_slide_stack':
        v4PaperSlideStack();
      case 'camera_whip_3d':
        v4CameraWhip3d();
      case 'spin_zoom':
        v4SpinZoom();
      case 'seamless_push':
        v4SeamlessPush();
      case 'tv_off_on':
        v4TvOffOn();
      case 'match_shape':
        v4MatchShape();
      default:
        return false;
    }
    return true;
  }

  // ------------------------------------------------------------ helpers

  static List<double> _sc(List<double> s, double k) => [s[0] * k, s[1] * k, s[2]];

  static List<double> _rz(List<double> r, double dz) => [r[0], r[1], r[2] + dz];

  static int _argb(List<double> c) {
    int ch(double v) => math.max(0, math.min(255, v.round()));
    return 0xFF000000 | (ch(c[0]) << 16) | (ch(c[1]) << 8) | ch(c[2]);
  }

  static int _darker(int argb, double f) {
    int ch(int shift) => math.max(0, math.min(255, (((argb >> shift) & 0xFF) * f).round()));
    return 0xFF000000 | (ch(16) << 16) | (ch(8) << 8) | ch(0);
  }

  /// Screen point → percent (0..100) of [l]'s box at time [t].
  (double, double) _pct(Layer l, double t, double sx, double sy) {
    final (lx, ly) = _Ctx._toLayer(_matrixAt(comp, l, t), sx, sy);
    final px = (lx / math.max(1.0, l.width) * 100).clamp(0.0, 100.0).toDouble();
    final py = (ly / math.max(1.0, l.height) * 100).clamp(0.0, 100.0).toDouble();
    return (px, py);
  }

  /// Moves helper [l] directly above [ref] in the stack.
  void _placeAbove(Layer l, Layer ref) {
    comp.layers.remove(l);
    comp.layers.insert(comp.indexOf(ref.id), l);
  }

  // ================================================================ types

  // Brush wipe: painterly strokes sweep the incoming on (brush_reveal effect).
  void v4BrushWipe() {
    final dir = choice('direction', 'right', const ['right', 'left', 'up', 'down']);
    final base = switch (dir) { 'left' => 180.0, 'down' => 90.0, 'up' => 270.0, _ => 0.0 };
    final ang = (base + n('angle', -8).clamp(-45, 45).toDouble() + 360) % 360;
    final e = fx(b, 'brush_reveal', values: {
      'strokes': [n('strokes', 3).clamp(2, 6).roundToDouble()],
      'angle': [ang],
      'roughness': [n('roughness', 60).clamp(0, 100).toDouble()],
    });
    _Ctx.keys(e.params['progress']!, [(t0, 0, _soft), (t1, 100, _soft)]);
    // The painted shot drifts in with the strokes and settles; the old one recedes.
    final ux = math.cos(ang * math.pi / 180), uy = math.sin(ang * math.pi / 180);
    _Ctx.key(b.prop(Props.position), t0, [bPos[0] - ux * w * 0.03, bPos[1] - uy * w * 0.03, bPos[2]], _outCubic);
    _Ctx.key(b.prop(Props.position), t1, bPos, _outCubic);
    _Ctx.key(b.prop(Props.scale), t0, _sc(bScale, 1.06), _outCubic);
    _Ctx.key(b.prop(Props.scale), t1, bScale, _outCubic);
    _Ctx.key(a.prop(Props.scale), t0, aScale, _inOut);
    _Ctx.key(a.prop(Props.scale), t1, _sc(aScale, 1.04), _inOut);
    _Ctx.keys(fx(a, 'color').params['brightness']!, [(t0, 0, _inOut), (t1, -20, _inOut)]);
  }

  // Bubble mask: the incoming grows out of a circle / speech bubble.
  void v4BubbleMask() {
    final shape = choice('shape', 'circle', const ['circle', 'bubble']);
    final pt = vec('point');
    final px = pt != null && pt.length >= 2 ? pt[0] : n('cx', 50) / 100 * w;
    final py = pt != null && pt.length >= 2 ? pt[1] : n('cy', 50) / 100 * h;
    final (cx, cy) = _pct(b, t1, px, py);
    final e = fx(b, 'shape_reveal', values: {
      'kind': [shape == 'bubble' ? 1.0 : 0.0],
      'cx': [cx],
      'cy': [cy],
      'tail': [(n('tail', 120) % 360 + 360) % 360],
      'rim': [n('rim', 8).clamp(0, 60).toDouble() * w / 1920],
      'rim_color': colorParam('rim_color', '#FFFFFF'),
    });
    _Ctx.keys(e.params['progress']!, [(t0, 0, _v4Grow), (t1, 100, _v4Grow)]);
    // The incoming settles out of the point; the old shot recedes into the dark.
    zoomKey(b, t0, 1.12, px, py, bPos, bScale, _outCubic);
    zoomKey(b, t1, 1, px, py, bPos, bScale, _outCubic);
    _Ctx.key(a.prop(Props.scale), t0, aScale, _inOut);
    _Ctx.key(a.prop(Props.scale), t1, _sc(aScale, 1.05), _inOut);
    _Ctx.keys(fx(a, 'color').params['brightness']!, [(t0, 0, _inOut), (t1, -28, _inOut)]);
  }

  // Light door: a vertical slit of light opens and swings wide.
  void v4LightDoor() {
    final x = n('x', 50).clamp(0, 100).toDouble() / 100 * w;
    final col = colorParam('color', '#FFF4E0');
    final argb = _argb(col);
    final glow = n('glow', 80).clamp(0, 100).toDouble();
    final s0 = math.max(2.0, w * 0.002), s1 = w * 0.16, s2 = 2 * math.max(x, w - x) + w * 0.12;
    // The door: a rect mask on the incoming, hairline → narrow (accelerating) → past the frame (decelerating).
    final mb = _matrixAt(comp, b, t1);
    _Box slit(double sw) => _Box(x - sw / 2, -h * 0.2, x + sw / 2, h * 1.2);
    final m = boxMask(b, mb, slit(s0), tag: 'door', feather: w * 0.004);
    final m1 = boxMask(b, mb, slit(s1), tag: 'door_mid');
    b.masks.remove(m1);
    final m2 = boxMask(b, mb, slit(s2), tag: 'door_end');
    b.masks.remove(m2);
    for (final k in ['center', 'size']) {
      final v0 = List<double>.of(m.props[k]!.staticValue);
      final v1 = m1.props[k]!.staticValue, v2 = m2.props[k]!.staticValue;
      _Ctx.key(m.props[k]!, t0, v0, _inCubic);
      _Ctx.key(m.props[k]!, cut, v1, _outCubic);
      _Ctx.key(m.props[k]!, t1, v2, Easing.hold);
      _Ctx.key(m.props[k]!, t1 + fr, [for (final v in v2) k == 'size' ? v * 4 : v], Easing.hold);
    }
    // Light: a glowing core filling the slit plus two hot edges riding the door edges.
    final core = overlay('light', name: 'Light door', type: LayerType.shape, width: s1, height: h * 1.4);
    core.shape = ShapeData(kind: 'rect', fill: argb);
    core.prop(Props.position).staticValue = [x, h / 2, 0];
    core.blendMode = 'screen';
    fx(core, 'blur', values: {'amount': [40]});
    fx(core, 'glow', values: {'amount': [glow], 'radius': [50]});
    _Ctx.key(core.prop(Props.scale), t0, [s0 / s1 * 100, 100, 100], _inCubic);
    _Ctx.key(core.prop(Props.scale), cut, [100, 100, 100], _outCubic);
    _Ctx.key(core.prop(Props.scale), t1, [s2 / s1 * 100, 100, 100], _outCubic);
    _Ctx.keys(core.prop(Props.opacity),
        [(t0, 0, _outCubic), (t0 + (cut - t0) * 0.35, 100, _soft), (cut, 85, _outCubic), (t1, 0, _outCubic)]);
    for (final side in const [-1.0, 1.0]) {
      final edge = overlay(side < 0 ? 'edge_l' : 'edge_r', name: 'Light door edge', type: LayerType.shape, width: math.max(4.0, w * 0.006), height: h * 1.4);
      edge.shape = ShapeData(kind: 'rect', fill: argb);
      fx(edge, 'blur', values: {'amount': [12]});
      fx(edge, 'glow', values: {'amount': [glow], 'radius': [36]});
      _Ctx.key(edge.prop(Props.position), t0, [x + side * s0 / 2, h / 2, 0], _inCubic);
      _Ctx.key(edge.prop(Props.position), cut, [x + side * s1 / 2, h / 2, 0], _outCubic);
      _Ctx.key(edge.prop(Props.position), t1, [x + side * s2 / 2, h / 2, 0], _outCubic);
      _Ctx.keys(edge.prop(Props.opacity),
          [(t0, 0, _outCubic), (t0 + (cut - t0) * 0.35, 100, _soft), (cut, 100, _outCubic), (t1, 0, _outCubic)]);
    }
    // Overexposed light inside the door, settling to the real picture.
    _Ctx.keys(fx(b, 'flash', values: {'color': col}).params['amount']!, [(t0, 95, _soft), (cut, 70, _outCubic), (t1, 0, _outCubic)]);
    _Ctx.keys(fx(b, 'blur').params['amount']!..staticValue = [0], [(t0, 12, _outCubic), (t1, 0, _outCubic)]);
    // The old shot leans into the light.
    zoomKey(a, t0, 1, x, h / 2, aPos, aScale, _inOut);
    zoomKey(a, t1, 1.06, x, h / 2, aPos, aScale, _inOut);
    _Ctx.keys(fx(a, 'color').params['brightness']!, [(t0, 0, _inOut), (cut, 14, _inOut), (t1, 22, _inOut)]);
  }

  // Cloud clear: cloud banks close over the outgoing and part over the incoming.
  void v4CloudClear() {
    hardCut();
    final split = choice('split', 'horizontal', const ['horizontal', 'vertical']);
    final clouds = overlay('clouds', name: 'Cloud bank');
    final e = fx(clouds, 'cloud_bank', values: {
      'axis': [split == 'vertical' ? 1.0 : 0.0],
      'density': [n('density', 70).clamp(0, 100).toDouble()],
      'color': colorParam('color', '#F4F6F8'),
      'shade': colorParam('shade', '#9AA6B4'),
    });
    _Ctx.keys(e.params['open']!, [(t0, 100, _inCubic), (cut, 0, _outCubic), (t1, 100, _outCubic)]);
    zoomKey(clouds, t0, 1, w / 2, h / 2, [w / 2, h / 2, 0], [100, 100, 100], _soft);
    zoomKey(clouds, t1, 1.35, w / 2, h / 2, [w / 2, h / 2, 0], [100, 100, 100], _soft);
    _Ctx.keys(clouds.prop(Props.opacity),
        [(t0, 0, _outCubic), (t0 + (cut - t0) * 0.4, 100, _soft), (cut + (t1 - cut) * 0.6, 100, _inOut), (t1, 0, _inOut)]);
    // Descending: the outgoing pushes in, the incoming lands from above.
    zoomKey(a, t0, 1, w / 2, h / 2, aPos, aScale, _inCubic);
    zoomKey(a, cut, 1.15, w / 2, h / 2, aPos, aScale, _inCubic);
    _Ctx.keys(fx(a, 'blur').params['amount']!..staticValue = [0], [(t0 + (cut - t0) * 0.5, 0, _inCubic), (cut, 12, _inCubic)]);
    final descend = n('descend', 1.25).clamp(1.0, 2.0).toDouble();
    zoomKey(b, cut, descend, w / 2, h / 2, bPos, bScale, _expoOut);
    zoomKey(b, t1, 1, w / 2, h / 2, bPos, bScale, _expoOut);
    _Ctx.keys(fx(b, 'blur').params['amount']!..staticValue = [0], [(cut, 14, _expoOut), (t1, 0, _expoOut)]);
    _Ctx.keys(fx(b, 'color').params['brightness']!, [(cut, 18, _outCubic), (t1, 0, _outCubic)]);
  }

  // Paper slide stack: the shot becomes a sheet that slides off the stack.
  void v4PaperSlideStack() {
    incomingOnTop(false);
    final (dx, dy) = dirVec('left');
    final s = n('size', 0.86).clamp(0.5, 0.97).toDouble();
    final paper = colorParam('paper', '#EFE8D8');
    final paperArgb = _argb(paper);
    final desk = underlay('desk', name: 'Desk', color: _argb(colorParam('desk', '#1C1814')));
    fx(desk, 'vignette', values: {'amount': [65], 'size': [55]});
    fx(desk, 'grain', values: {'amount': [18]});
    // Two sheets under the incoming one: the edges of the stack.
    for (final (i, rot, ox, oy) in [(1, -2.4, -w * 0.006, h * 0.009), (2, 1.8, w * 0.008, h * 0.004)]) {
      final sh = overlay('sheet$i', name: 'Paper stack', type: LayerType.shape, width: w, height: h);
      sh.shape = ShapeData(kind: 'rect', fill: paperArgb, fill2: _darker(paperArgb, 0.86));
      _placeAbove(sh, desk);
      sh.prop(Props.position).staticValue = [w / 2 + ox, h / 2 + oy, 0];
      sh.prop(Props.rotation).staticValue = [0, 0, rot];
      _Ctx.key(sh.prop(Props.scale), t0, [100 * s, 100 * s, 100], _inOut);
      _Ctx.key(sh.prop(Props.scale), t1, [102, 102, 100], _inOut);
      fx(sh, 'shadow', values: {'distance': [10], 'blur': [18], 'opacity': [45]});
    }
    final p1 = t0 + dur * 0.3, rot0 = t0 + dur * 0.22, aEnd = cut + (t1 - cut) * 0.35;
    final cx = w / 2, cy = h / 2;
    List<double> shrunk(List<double> pos) => [cx + (pos[0] - cx) * s, cy + (pos[1] - cy) * s, pos[2]];
    final ap = shrunk(aPos);
    final span = (dy == 0 ? w : h) * 1.15;
    // Top sheet: shrinks into a sheet (small anticipation), then slides off with a tilt.
    _Ctx.key(a.prop(Props.scale), t0, aScale, _inOut);
    _Ctx.key(a.prop(Props.scale), p1, _sc(aScale, s), _inCubic);
    _Ctx.key(a.prop(Props.scale), aEnd, _sc(aScale, s * 1.03), _inCubic);
    _Ctx.key(a.prop(Props.position), t0, aPos, _inOut);
    _Ctx.key(a.prop(Props.position), p1, [ap[0] - dx * w * 0.012, ap[1] - dy * h * 0.012, ap[2]], _inCubic);
    _Ctx.key(a.prop(Props.position), aEnd, [ap[0] + dx * span, ap[1] + dy * span, ap[2]], _inCubic);
    final tilt = (dx + dy) < 0 ? -7.0 : 7.0;
    _Ctx.key(a.prop(Props.rotation), rot0, aRot, _inCubic);
    _Ctx.key(a.prop(Props.rotation), aEnd, _rz(aRot, tilt), _inCubic);
    final lwA = 12 / math.max(0.05, s * aScale[0] / 100);
    _Ctx.keys(fx(a, 'outline', values: {'color': paper}).params['width']!, [(t0, 0, _inOut), (p1, lwA, _inOut)]);
    _Ctx.keys(fx(a, 'shadow', values: {'distance': [26], 'blur': [34]}).params['opacity']!,
        [(t0, 0, _inOut), (p1, 55, _inOut), (aEnd, 70, _inOut)]);
    fx(a, 'motion_blur', values: {'amount': [60]});
    _setEnd(a, aEnd + fr);
    // Next sheet: waits on the stack, then rises to full frame.
    final bp = shrunk(bPos);
    _Ctx.key(b.prop(Props.scale), t0, _sc(bScale, s * 0.985), _soft);
    _Ctx.key(b.prop(Props.scale), cut, _sc(bScale, s), _inOut);
    _Ctx.key(b.prop(Props.scale), t1, bScale, _inOut);
    _Ctx.key(b.prop(Props.position), cut, bp, _inOut);
    _Ctx.key(b.prop(Props.position), t1, bPos, _inOut);
    final lwB = 12 / math.max(0.05, s * bScale[0] / 100);
    _Ctx.keys(fx(b, 'outline', values: {'color': paper}).params['width']!, [(cut, lwB, _inOut), (t1, 0, _inOut)]);
    _Ctx.keys(fx(b, 'shadow', values: {'distance': [14], 'blur': [22]}).params['opacity']!, [(cut, 50, _inOut), (t1, 0, _inOut)]);
    _Ctx.keys(fx(b, 'color').params['brightness']!, [(t0, -14, _inOut), (cut, -6, _inOut), (t1, 0, _inOut)]);
  }

  // 3D camera whip: both shots swivel in perspective, blur peaks on the cut.
  void v4CameraWhip3d() {
    final (dx, dy) = dirVec('left');
    final horizontal = dy == 0;
    final sw = n('swivel', 65).clamp(10, 85).toDouble();
    final tilt = n('tilt', 6).clamp(-30, 30).toDouble();
    // Without a 3D camera a 3D layer at rest looks exactly like a 2D one
    // (default perspective), so the shots can become 3D for a real swivel.
    final real3d = comp.camera.mode != CameraMode.threeD || (a.is3D && b.is3D);
    if (real3d) {
      for (final l in [a, b]) {
        if (!l.is3D) {
          l.is3D = true;
          log.add('camera_whip_3d: "${l.id}" is now a 3D layer (same picture at rest)');
        }
      }
    } else {
      log.add('camera_whip_3d: the comp has a 3D camera and the shots are 2D — swivel faked with a squash (make both shots 3D for real perspective)');
    }
    final span = (horizontal ? w : h) * 0.55;
    final push = w * 0.35;
    final amt = horizontal ? dx * sw : -dy * sw;
    List<double> rot(List<double> r, double ang, double roll) =>
        horizontal ? [r[0], r[1] + ang, r[2] + roll] : [r[0] + ang, r[1], r[2] + roll];
    // Outgoing: accelerates into the swivel.
    _Ctx.key(a.prop(Props.rotation), t0, aRot, _expoIn);
    _Ctx.key(a.prop(Props.rotation), cut, rot(aRot, amt, tilt), _expoIn);
    _Ctx.key(a.prop(Props.position), t0, aPos, _expoIn);
    _Ctx.key(a.prop(Props.position), cut, [aPos[0] + dx * span, aPos[1] + dy * span, aPos[2] + push], _expoIn);
    // Incoming: comes out of the swivel at full speed and settles.
    _Ctx.key(b.prop(Props.rotation), cut, rot(bRot, -amt, -tilt), _expoOut);
    _Ctx.key(b.prop(Props.rotation), t1, bRot, _expoOut);
    _Ctx.key(b.prop(Props.position), cut, [bPos[0] - dx * span, bPos[1] - dy * span, bPos[2] + push], _expoOut);
    _Ctx.key(b.prop(Props.position), t1, bPos, _expoOut);
    if (!real3d) {
      final sx = horizontal ? 0.45 : 1.0, sy = horizontal ? 1.0 : 0.45;
      _Ctx.key(a.prop(Props.scale), t0, aScale, _expoIn);
      _Ctx.key(a.prop(Props.scale), cut, [aScale[0] * sx, aScale[1] * sy, aScale[2]], _expoIn);
      _Ctx.key(b.prop(Props.scale), cut, [bScale[0] * sx, bScale[1] * sy, bScale[2]], _expoOut);
      _Ctx.key(b.prop(Props.scale), t1, bScale, _expoOut);
    }
    for (final l in [a, b]) {
      fx(l, 'motion_blur', values: {'amount': [100]});
    }
    _Ctx.keys(fx(a, 'blur').params['amount']!..staticValue = [0], [(t0 + (cut - t0) * 0.4, 0, _expoIn), (cut, 22, _expoIn)]);
    _Ctx.keys(fx(b, 'blur').params['amount']!..staticValue = [0], [(cut, 22, _expoOut), (t1, 0, _expoOut)]);
    _setEnd(a, cut + fr);
    _setStart(b, cut - fr);
  }

  // Spin zoom: the outgoing spins and crashes in, the incoming spins out and settles.
  void v4SpinZoom() {
    hardCut();
    final sgn = choice('spin', 'cw', const ['cw', 'ccw']) == 'cw' ? 1.0 : -1.0;
    final ang = n('angle', 45).clamp(10, 180).toDouble() * sgn;
    final k = n('zoom', 2.5).clamp(1.2, 6.0).toDouble();
    final cxp = n('cx', 50).clamp(0, 100).toDouble(), cyp = n('cy', 50).clamp(0, 100).toDouble();
    final cx = cxp / 100 * w, cy = cyp / 100 * h;
    underlay('spin_bg', name: 'Spin backdrop', color: 0xFF050506);
    zoomKey(a, t0, 1, cx, cy, aPos, aScale, _expoIn);
    zoomKey(a, cut, k, cx, cy, aPos, aScale, _expoIn);
    _Ctx.key(a.prop(Props.rotation), t0, aRot, _expoIn);
    _Ctx.key(a.prop(Props.rotation), cut, _rz(aRot, ang), _expoIn);
    final kb = math.max(1.2, k * 0.7);
    zoomKey(b, cut, kb, cx, cy, bPos, bScale, _expoOut);
    zoomKey(b, t1, 1, cx, cy, bPos, bScale, _expoOut);
    _Ctx.key(b.prop(Props.rotation), cut, _rz(bRot, -ang * 0.5), _expoOut);
    _Ctx.key(b.prop(Props.rotation), t1, bRot, _expoOut);
    _Ctx.keys(fx(a, 'radial_blur', values: {'cx': [cxp], 'cy': [cyp]}).params['amount']!, [(t0, 0, _expoIn), (cut, 85, _expoIn)]);
    _Ctx.keys(fx(b, 'radial_blur', values: {'cx': [cxp], 'cy': [cyp]}).params['amount']!, [(cut, 70, _expoOut), (t1, 0, _expoOut)]);
    for (final l in [a, b]) {
      fx(l, 'motion_blur', values: {'amount': [100]});
    }
    if (flag('flash', false)) {
      _Ctx.keys(fx(a, 'flash').params['amount']!, [(t0 + (cut - t0) * 0.5, 0, _expoIn), (cut, 80, _expoIn)]);
      _Ctx.keys(fx(b, 'flash').params['amount']!, [(cut, 80, _expoOut), (cut + (t1 - cut) * 0.6, 0, _expoOut)]);
    }
  }

  // Seamless push: the two shots are one strip; position and scale share one
  // ease, so the seam stays exact while the camera creeps in.
  void v4SeamlessPush() {
    final (dx, dy) = dirVec('left');
    final span = (dy == 0 ? w : h) + n('gap', 0).clamp(0, 400).toDouble();
    final k = n('push', 1.04).clamp(1.0, 1.3).toDouble();
    final cx = w / 2, cy = h / 2;
    List<double> at(List<double> rest, double off, double kk) =>
        [cx + (rest[0] - cx + dx * off) * kk, cy + (rest[1] - cy + dy * off) * kk, rest[2]];
    for (final (l, pos, sc, o0) in [(a, aPos, aScale, 0.0), (b, bPos, bScale, -span)]) {
      _Ctx.key(l.prop(Props.position), t0, at(pos, o0, 1), _soft);
      _Ctx.key(l.prop(Props.position), t1, at(pos, o0 + span, k), _soft);
      _Ctx.key(l.prop(Props.scale), t0, sc, _soft);
      _Ctx.key(l.prop(Props.scale), t1, _sc(sc, k), _soft);
      fx(l, 'motion_blur', values: {'amount': [45]});
    }
    scaleAfter(b, t1, k); // the incoming keeps the crept-in framing
  }

  // TV off / on: CRT collapse to a glowing line and dot, then the reverse.
  void v4TvOffOn() {
    hardCut();
    final col = colorParam('color', '#E8F2FF');
    final pa = t0 + (cut - t0) * 0.55; // line formed
    final pc = cut + (t1 - cut) * 0.4; // next line formed
    underlay('crt', name: 'CRT black', color: 0xFF000000);
    // Outgoing: vertical collapse with a white-hot flash, then the line shrinks to a dot.
    _Ctx.key(a.prop(Props.scale), t0, aScale, _expoIn);
    _Ctx.key(a.prop(Props.scale), pa, [aScale[0] * 1.03, aScale[1] * 0.008, aScale[2]], _inOut);
    _Ctx.key(a.prop(Props.scale), cut, [aScale[0] * 0.006, aScale[1] * 0.008, aScale[2]], _inOut);
    _Ctx.keys(fx(a, 'flash', values: {'color': col}).params['amount']!, [(t0, 0, _expoIn), (pa, 100, _expoIn)]);
    // The glowing beam bridging both: line → dot → line.
    final beam = overlay('beam', name: 'CRT beam', type: LayerType.shape, width: w, height: math.max(4.0, h * 0.012));
    beam.shape = ShapeData(kind: 'ellipse', fill: _argb(col));
    beam.blendMode = 'screen';
    fx(beam, 'blur', values: {'amount': [6]});
    fx(beam, 'glow', values: {'amount': [85], 'radius': [30]});
    _Ctx.key(beam.prop(Props.scale), pa, [103, 100, 100], _inOut);
    _Ctx.key(beam.prop(Props.scale), cut, [0.8, 100, 100], _outCubic);
    _Ctx.key(beam.prop(Props.scale), pc, [103, 100, 100], _outCubic);
    _Ctx.keys(beam.prop(Props.opacity),
        [(t0 + (pa - t0) * 0.6, 0, _outCubic), (pa, 100, _soft), (pc, 100, _inOut), (pc + (t1 - pc) * 0.5, 0, _inOut)]);
    // Incoming: dot → line → full picture, flash and colour fringing fading.
    _Ctx.key(b.prop(Props.scale), cut, [bScale[0] * 0.006, bScale[1] * 0.008, bScale[2]], _outCubic);
    _Ctx.key(b.prop(Props.scale), pc, [bScale[0] * 1.03, bScale[1] * 0.008, bScale[2]], _expoOut);
    _Ctx.key(b.prop(Props.scale), t1, bScale, _expoOut);
    _Ctx.keys(fx(b, 'flash', values: {'color': col}).params['amount']!,
        [(cut, 100, _soft), (pc + (t1 - pc) * 0.2, 85, _outCubic), (t1, 0, _outCubic)]);
    _Ctx.keys(fx(b, 'chromatic_aberration').params['amount']!, [(pc, 60, _outCubic), (t1, 0, _outCubic)]);
  }

  // Match shape: a region of the outgoing travels / resizes into the matching
  // region of the incoming, crossfades there, then the window opens.
  void v4MatchShape() {
    incomingOnTop(false);
    final shape = choice('shape', 'circle', const ['circle', 'rect']);
    final fp = vec('from_point') ?? [w / 2, h / 2];
    final tp = vec('to_point') ?? fp;
    if (fp.length < 2 || tp.length < 2) throw ArgumentError('match_shape from_point / to_point must be [x, y]');
    (double, double) sz(String k, (double, double) d) {
      final v = vec(k);
      if (v == null) return d;
      final x = math.max(8.0, v[0]);
      return (x, v.length > 1 ? math.max(8.0, v[1]) : x);
    }

    final (fw, fh) = sz('from_size', (h * 0.35, h * 0.35));
    final (tw, th) = sz('to_size', (fw, fh));
    final m = math.sqrt((tw * th) / (fw * fh)); // uniform scale of the outgoing content
    final p1 = t0 + (cut - t0) * 0.5, mv0 = t0 + (cut - t0) * 0.3, fadeEnd = cut + dur * 0.12;
    final big = math.sqrt(w * w + h * h) * 2.4;
    // Window on the outgoing: closes from the full frame onto the region, then morphs to the target aspect.
    final ma = _matrixAt(comp, a, t0);
    final win = boxMask(a, ma, _Box.around(fp[0], fp[1], fw, fh),
        tag: 'shape', shape: shape == 'circle' ? 'ellipse' : 'rect', feather: n('feather', 3).clamp(0, 200).toDouble());
    final small = List<double>.of(win.props['size']!.staticValue);
    final kx = small[0] / fw, ky = small[1] / fh; // layer px per screen px
    final size = win.props['size']!;
    _Ctx.key(size, t0, [big * kx, big * ky], _inOut);
    _Ctx.key(size, p1, small, _inOut);
    _Ctx.key(size, cut, [tw / m * kx, th / m * ky], _inOut);
    // The outgoing content rides its window to the incoming region.
    _Ctx.key(a.prop(Props.position), mv0, aPos, _inOut);
    _Ctx.key(a.prop(Props.position), cut,
        a.parentId == null ? [tp[0] + (aPos[0] - fp[0]) * m, tp[1] + (aPos[1] - fp[1]) * m, aPos[2]] : List<double>.of(aPos), _inOut);
    _Ctx.key(a.prop(Props.scale), mv0, aScale, _inOut);
    _Ctx.key(a.prop(Props.scale), cut, _sc(aScale, m), _inOut);
    _Ctx.keys(a.prop(Props.opacity), [(cut - dur * 0.06, aOpacity, _inOut), (fadeEnd, 0, _inOut)]);
    fx(a, 'motion_blur', values: {'amount': [50]});
    _setEnd(a, fadeEnd + fr);
    // The incoming waits in the dark; a hole opens at its region and grows to the full frame.
    final dimOp = n('dim', 70).clamp(0, 100).toDouble();
    final dim = overlay('dim', name: 'Match shape dim', color: 0xFF000000);
    _placeAbove(dim, b);
    _Ctx.keys(dim.prop(Props.opacity), [(t0, 0, _inOut), (p1, dimOp, _inOut), (cut, dimOp, _inOut), (t1, 0, _inOut)]);
    final hole = Mask(id: '${dim.id}_hole', shape: shape == 'circle' ? 'ellipse' : 'rect', invert: true, props: {
      'center': AnimProp([tp[0], tp[1]]),
      'size': AnimProp([0, 0]),
      'feather': AnimProp([math.min(tw, th) * 0.06]),
    });
    _Ctx.key(hole.props['size']!, cut - fr, [0, 0], Easing.hold);
    _Ctx.key(hole.props['size']!, cut, [tw, th], _inOut);
    _Ctx.key(hole.props['size']!, t1, [big, big], _inOut);
    dim.masks.add(hole);
    zoomKey(b, t0, 1.04, tp[0], tp[1], bPos, bScale, _soft);
    zoomKey(b, t1, 1, tp[0], tp[1], bPos, bScale, _soft);
  }
}
