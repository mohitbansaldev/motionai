part of 'components.dart';

// v4-evid >>> Documentary evidence & character kit seen in the Nitish Rajput
// references (docs/NR_CLIP_ANALYSIS.md): magnifier loupe, "analyzing" bar,
// flag-head figure, hand props, held polaroid, light-door reveal, newspaper
// page, clipboard, web / post / document card, cross-out grid, floating ? / !.
// Everything is built from ordinary edit commands (one add_component = one
// undo step) with the V3 evidence helpers (_ev*): paper textures, soft
// shadows, slight tilts. No stamps.

const _v4EvidTypes = [
  'loupe', 'analyzing_bar', 'flag_head', 'hand_prop', 'held_photo', 'light_door', 'newspaper_page', 'clipboard_doc',
  'web_card', 'cross_out_grid', 'question_marks',
];

const _v4EvidLabels = {
  'loupe': 'Magnifier Loupe',
  'analyzing_bar': 'Analyzing Bar',
  'flag_head': 'Flag-Head Figure',
  'hand_prop': 'Hand Prop',
  'held_photo': 'Held Polaroid',
  'light_door': 'Light Door Reveal',
  'newspaper_page': 'Newspaper Page',
  'clipboard_doc': 'Clipboard Document',
  'web_card': 'Web / Post / Document Card',
  'cross_out_grid': 'Cross-out Grid',
  'question_marks': 'Floating Question Marks',
};

List<Map<String, dynamic>>? _v4EvidBuild(Project p, Map<String, dynamic> c, _B b) {
  switch ('${c['type']}') {
    case 'loupe':
      return _v4eLoupe(b, p);
    case 'analyzing_bar':
      return _v4eAnalyzing(b);
    case 'flag_head':
      return _v4eFlagHead(b, p);
    case 'hand_prop':
      return _v4eHandProp(b, p);
    case 'held_photo':
      return _v4eHeldPhoto(b, p);
    case 'light_door':
      return _v4eLightDoor(b, p);
    case 'newspaper_page':
      return _v4eNewspaper(b, p);
    case 'clipboard_doc':
      return _v4eClipboard(b, p);
    case 'web_card':
      return _v4eWebCard(b, p);
    case 'cross_out_grid':
      return _v4eCrossGrid(b, p);
    case 'question_marks':
      return _v4eQuestionMarks(b, p);
  }
  return null;
}

// ------------------------------------------------------------------ helpers

/// A point in comp px, or as fractions of the frame when both values are 0..1.
List<double>? _v4ePoint(_B b, dynamic v) {
  if (v is List && v.length >= 2 && v[0] is num && v[1] is num) {
    final x = (v[0] as num).toDouble(), y = (v[1] as num).toDouble();
    return (x >= 0 && x <= 1 && y >= 0 && y <= 1) ? [x * b.w, y * b.h] : [x, y];
  }
  return null;
}

/// Photo / video cover-fitted into a bw × bh box centred on x, y (rect or ellipse crop).
List<Map<String, dynamic>> _v4eCrop(_B b, String part, MediaAsset m, double x, double y, double bw, double bh,
    {String shape = 'rect', String? parent, double? st, double? du, double feather = 0}) {
  final s = math.max(bw / math.max(1, m.width), bh / math.max(1, m.height));
  return [
    b.media(part, m, x, y, widthPx: m.width * s, parent: parent, st: st, du: du),
    {'op': 'add_mask', 'layer': b.id(part), 'shape': shape, 'center': [m.width / 2, m.height / 2], 'size': [bw / s, bh / s], 'feather': feather},
  ];
}

/// Soft blurred ellipse (contact shadow, light halo) centred on x, y.
List<Map<String, dynamic>> _v4eSoft(_B b, String part, double x, double y, double sw, double sh, String fill, double blur,
        {String? parent, String name = 'Soft shadow'}) =>
    [
      {...b.shape(part, 'ellipse', sw, sh, x, y, fill: fill), 'name': name, if (parent != null) 'parent': parent},
      b.fx(b.id(part), 'blur', {'amount': blur}),
    ];

/// Greeked body copy: [rows] rows of short strokes (word blocks) in a column
/// starting at x0, y0, with paragraph breaks and indents. Flat segments for
/// [_evRings].
List<List<double>> _v4eGreek(double x0, double y0, double cw, int rows, double lead, int seed) {
  final rnd = math.Random(seed);
  final out = <List<double>>[];
  var left = 5 + rnd.nextInt(5);
  var indent = true;
  for (int r = 0; r < rows; r++) {
    final y = y0 + r * lead;
    final last = left == 0 || r == rows - 1;
    final end = x0 + cw * (last ? 0.4 + rnd.nextDouble() * 0.4 : 1.0);
    var x = x0 + (indent ? cw * 0.07 : 0.0);
    indent = false;
    while (x < end - cw * 0.03) {
      final wl = math.min(end - x, cw * (0.05 + rnd.nextDouble() * 0.14));
      out.add([x, y, x + wl, y]);
      x += wl + cw * 0.025;
    }
    if (last) {
      left = 5 + rnd.nextInt(5);
      indent = true;
    } else {
      left--;
    }
  }
  return out;
}

/// Marker strip that sweeps on left → right from x0 (a rect scaled from its
/// left edge), starting at [t].
List<Map<String, dynamic>> _v4eSweep(_B b, String part, double x0, double yc, double sw, double sh, String color, double t, double d,
    {String? parent}) {
  final id = b.id(part);
  return [
    {
      ...b.shape(part, 'rect', sw, sh, x0 + sw / 2, yc, fill: color, corner: sh * 0.12),
      'name': 'Highlight', 'start': t, 'duration': math.max(0.1, b.end - t),
      if (parent != null) 'parent': parent,
    },
    b.setp(id, 'anchor', [0, sh / 2, 0]),
    b.setp(id, 'position', [x0, yc, 0]),
    _evKf(id, 'scale', t, [0.5, 100, 100], _evPen),
    _evKf(id, 'scale', t + d, [100, 100, 100]),
  ];
}

/// Group push that lands on a child point: the group scales 100 → z·100 while
/// the point (hx, hy in group coordinates) moves [pull] of the way to the
/// frame centre; a slow drift before and after (no dead hold).
List<Map<String, dynamic>> _v4eZoomTo(_B b, double gx, double gy, double hx, double hy, double z, double t, double d,
    {double tilt = 0, double pull = 0.6}) {
  final a = tilt * math.pi / 180;
  final rx = hx * math.cos(a) - hy * math.sin(a), ry = hx * math.sin(a) + hy * math.cos(a);
  final px = gx + rx, py = gy + ry;
  final tx = px + (b.w / 2 - px) * pull, ty = py + (b.h / 2 - py) * pull;
  return [
    _evKf(b.g, 'scale', b.start, [100, 100, 100], 'linear'),
    _evKf(b.g, 'scale', t, [102, 102, 100], _evInOut),
    _evKf(b.g, 'scale', t + d, [z * 100, z * 100, 100], 'linear'),
    _evKf(b.g, 'scale', math.max(t + d + 0.1, b.end), [z * 100 + 2, z * 100 + 2, 100]),
    _evKf(b.g, 'position', t, [gx, gy, 0], _evInOut),
    _evKf(b.g, 'position', t + d, [tx - z * rx, ty - z * ry, 0]),
  ];
}

/// Slow continuous push of the group (100 → 100 + [amount] %) over its life.
List<Map<String, dynamic>> _v4eDrift(_B b, double amount) => [
      _evKf(b.g, 'scale', b.start, [100, 100, 100], 'linear'),
      _evKf(b.g, 'scale', b.end, [100 + amount, 100 + amount, 100]),
    ];

/// Group enter: rises [rise] px with a small turn, expo-out.
List<Map<String, dynamic>> _v4eRise(_B b, double gx, double gy, double tilt, {double rise = 0, double turn = 3, double d = 0.55}) => [
      _evKf(b.g, 'position', b.start, [gx, gy + (rise == 0 ? b.h * 0.14 : rise), 0], _evExpoOut),
      _evKf(b.g, 'position', b.start + d, [gx, gy, 0]),
      _evKf(b.g, 'rotation', b.start, [0, 0, tilt + turn], _evExpoOut),
      _evKf(b.g, 'rotation', b.start + d, [0, 0, tilt]),
    ];

/// Moves the group and everything under it into precomp "<id>_pc", shown by one
/// 3D layer "<id>_3d" that settles from a tilt and keeps drifting (the same
/// recipe as the article's tilt3d). Call it last: later commands cannot reach
/// the group's layers without in_comp.
List<Map<String, dynamic>> _v4eTilt3d(_B b, List<Map<String, dynamic>> cmds, double gx, double gy, dynamic spec, String name) {
  final ids = <String>{b.g};
  for (final c in cmds) {
    if (c['op'] == 'add_layer' && ids.contains(c['parent'])) ids.add('${c['id']}');
  }
  final pc = b.id('pc'), cl = b.id('3d');
  List<double> v3(dynamic v, List<double> d) =>
      v is List && v.length >= 2 ? [for (int k = 0; k < 3; k++) k < v.length ? (v[k] as num).toDouble() : 0.0] : d;
  final m = spec is Map ? Map<String, dynamic>.from(spec) : const <String, dynamic>{};
  final from = v3(m['from'], [10, -12, 0]), to = v3(m['to'], [4, -5, 0]);
  final d = (m['duration'] as num?)?.toDouble() ?? 1.1;
  return [
    {'op': 'precompose', 'layers': ids.toList(), 'id': pc, 'layer_id': cl, 'name': name},
    {'op': 'update_layer', 'layer': cl, 'is3d': true},
    b.setp(cl, 'anchor', [gx, gy, 0]),
    b.setp(cl, 'position', [gx, gy, 0]),
    _evKf(cl, 'rotation', b.start, from, _evExpoOut),
    _evKf(cl, 'rotation', b.start + d, to, 'linear'),
    _evKf(cl, 'rotation', math.max(b.start + d + 0.1, b.end), [to[0] * 0.7, to[1] * 0.7, to[2]]),
  ];
}

/// Lines a text needs in a box [w] wide ([k] = mean glyph width / font size).
double _v4eLines(String t, double fs, double w, [double k = 0.52]) =>
    math.max(1, (t.length * fs * k / math.max(1.0, w)).ceil()).toDouble();

// -------------------------------------------------------------------- loupe

/// Magnifier lens sliding over a layer: a scaled copy of the target shows only
/// inside the lens (track matte), metal rim, glass highlight, soft shadow.
List<Map<String, dynamic>> _v4eLoupe(_B b0, Project p) {
  final comp = p.editComp;
  final tid = b0.c['target'] ?? b0.c['layer'];
  final target = tid == null ? null : comp.layerById('$tid');
  if (tid != null && target == null) throw ArgumentError('loupe "target" must be a layer id in this comp, got "$tid"');
  if (target != null && (target.type == LayerType.nullObject || target.type == LayerType.audio)) {
    throw ArgumentError('loupe "target" must be a visible layer (image, video, text, shape, comp), not the group "$tid" — e.g. an article page image "<id>_a0_img"');
  }
  final pts = <List<double>>[];
  final raw = b0.c['points'];
  if (raw is List) {
    for (final e in raw) {
      final q = _v4ePoint(b0, e);
      if (q != null) pts.add(q);
    }
  }
  if (pts.isEmpty) {
    final box = target == null ? null : _evScreenBox(comp, target.id, b0.start);
    if (box != null) {
      pts.add([box[0] + (box[2] - box[0]) * 0.36, box[1] + (box[3] - box[1]) * 0.4]);
      pts.add([box[0] + (box[2] - box[0]) * 0.64, box[1] + (box[3] - box[1]) * 0.58]);
    } else {
      pts.add([b0.w * 0.42, b0.h * 0.45]);
      pts.add([b0.w * 0.6, b0.h * 0.55]);
    }
  }
  final n = pts.length;
  final dwell0 = b0.n('dwell', 0.9), travel0 = b0.n('travel', 0.6);
  final b = _evWithDur(b0, 0.5 + n * dwell0 + (n - 1) * travel0 + 0.45);
  final fit = math.min(1.0, math.max(0.3, b.dur - 0.9) / math.max(0.1, n * dwell0 + (n - 1) * travel0));
  final dwell = dwell0 * fit, travel = travel0 * fit;
  final d = _evSize(b, 'size', 0.3, b.h);
  final zoom = b.n('zoom', 2).clamp(1.05, 8.0).toDouble();
  final tIn = b.start + math.min(0.5, b.dur * 0.2);
  final from = _v4ePoint(b, b.c['from']) ?? [pts.first[0] + d * 0.9, pts.first[1] + d * 0.9];

  // Lens centre over time: slide in, then dwell on / glide between the points.
  final keys = <(double, List<double>, dynamic)>[(b.start, from, _evExpoOut)];
  var t = tIn;
  for (int i = 0; i < n; i++) {
    keys.add((t, pts[i], 'linear'));
    t += dwell;
    if (i < n - 1) {
      keys.add((t, pts[i], _evInOut));
      t += travel;
    }
  }
  final leave = b.str('exit', 'slide') == 'slide';
  if (leave) {
    final t0 = math.max(t, b.end - 0.4);
    keys.add((t0, pts.last, _evExpoIn));
    keys.add((math.max(t0 + 0.1, b.end - 0.02), from, 'linear'));
  }

  final cmds = b.group('Loupe', x: from[0], y: from[1]);
  for (final (kt, kp, ke) in keys) {
    cmds.add(_evKf(b.g, 'position', kt, [kp[0], kp[1], 0], ke));
  }
  cmds.add(_evKf(b.g, 'scale', b.start, [70, 70, 100], _evBack));
  cmds.add(_evKf(b.g, 'scale', tIn, [100, 100, 100]));

  final rw = d * 0.055;
  cmds.addAll(_v4eSoft(b, 'shadow', d * 0.035, d * 0.06, d * 1.12, d * 1.12, '#73000000', 30));
  if (b.flag('handle', true)) {
    final ha = b.n('handle_angle', 42);
    final rad = ha * math.pi / 180;
    final hl = d * 0.62, hw = d * 0.105;
    final hd = d / 2 + rw * 0.7 + hl / 2;
    cmds.add(b.shape('handle', 'rect', hl, hw, math.cos(rad) * hd, math.sin(rad) * hd, fill: '#3A332C', fill2: '#14110E', corner: hw * 0.45));
    cmds.add(b.setp(b.id('handle'), 'rotation', [0, 0, ha]));
    cmds.add(b.fx(b.id('handle'), 'shadow', {'distance': d * 0.04, 'blur': 22, 'opacity': 50}));
    final fd = d / 2 + rw + d * 0.04;
    cmds.add(b.shape('ferrule', 'rect', d * 0.09, hw * 0.84, math.cos(rad) * fd, math.sin(rad) * fd, fill: '#CFCAC0', fill2: '#6F6A62', corner: hw * 0.12));
    cmds.add(b.setp(b.id('ferrule'), 'rotation', [0, 0, ha]));
  }
  cmds.add(b.shape('back', 'ellipse', d, d, 0, 0, fill: '#1A1D21', fill2: '#0B0C0E'));

  if (target != null) {
    // The magnified copy: same parent as the target; scaling it about the lens
    // point L by M is  position' = L + M·(position − L),  scale' = M·scale
    // (L in the parent's coordinates), keyed at the lens key times.
    final cp = b.id('zoom');
    cmds.add({...b.shape('clip', 'ellipse', d, d, 0, 0, fill: '#FFFFFF'), 'name': 'Lens matte'});
    cmds.add({'op': 'duplicate_layer', 'layer': target.id, 'new_id': cp});
    cmds.add({'op': 'reorder_layer', 'layer': cp, 'index': 0});
    cmds.add({'op': 'update_layer', 'layer': cp, 'name': 'Loupe zoom', 'matte': {'layer': b.id('clip'), 'mode': 'alpha'}});
    cmds.add({'op': 'clear_keyframes', 'target': cp, 'prop': 'position', 'time': b.start});
    cmds.add({'op': 'clear_keyframes', 'target': cp, 'prop': 'scale', 'time': b.start});
    final parentId = target.parentId;
    final parent = parentId == null ? null : comp.layerById(parentId);
    for (final (kt, kp, ke) in keys) {
      var lx = kp[0], ly = kp[1];
      if (parent != null) {
        final inv = Evaluator.worldMatrix(comp, parent, kt).clone();
        if (inv.determinant().abs() > 1e-12) {
          inv.invert();
          final q = projectPoint(inv, lx, ly);
          lx = q.x;
          ly = q.y;
        }
      }
      final pp = target.prop(Props.position).valueAt(kt);
      final ss = target.prop(Props.scale).valueAt(kt);
      cmds.add(_evKf(cp, 'position', kt, [lx + (pp[0] - lx) * zoom, ly + (pp[1] - ly) * zoom, pp.length > 2 ? pp[2] : 0.0], ke));
      cmds.add(_evKf(cp, 'scale', kt, [ss[0] * zoom, ss[1] * zoom, ss.length > 2 ? ss[2] : 100.0], ke));
    }
  }

  // Glass and rim on top of the magnified copy.
  cmds.add(b.shape('tint', 'ellipse', d, d, 0, 0, fill: '#14CFE8FF', fill2: '#00FFFFFF'));
  cmds.add(b.shape('inner', 'ellipse', d * 0.985, d * 0.985, 0, 0, fill: 'none', stroke: '#66000000', strokeWidth: d * 0.03));
  cmds.add(b.fx(b.id('inner'), 'blur', {'amount': 10}));
  final ring = b.str('ring_color', '#1D1D20');
  cmds.add(b.shape('rim', 'ellipse', d + rw, d + rw, 0, 0, fill: 'none', stroke: ring, strokeWidth: rw));
  cmds.add(b.shape('rim_in', 'ellipse', d + rw * 0.2, d + rw * 0.2, 0, 0, fill: 'none', stroke: '#B3000000', strokeWidth: math.max(1.5, rw * 0.16)));
  cmds.add(b.shape('rim_hi', 'ellipse', d + rw * 1.55, d + rw * 1.55, 0, 0, fill: 'none', stroke: '#8CFFFFFF', strokeWidth: math.max(1.5, rw * 0.13)));
  cmds.add(b.shape('gloss', 'ellipse', d * 0.6, d * 0.28, -d * 0.1, -d * 0.27, fill: '#42FFFFFF', fill2: '#00FFFFFF'));
  cmds.add(b.setp(b.id('gloss'), 'rotation', [0, 0, -20]));
  cmds.add(b.shape('glint', 'ellipse', d * 0.08, d * 0.05, d * 0.25, d * 0.27, fill: '#33FFFFFF'));
  return _evFinish(b, cmds, enter: 'none', exit: null);
}

// ------------------------------------------------------------ analyzing_bar

/// Small dark HUD plate: pulsing lamp, label, ticking percentage, progress bar.
List<Map<String, dynamic>> _v4eAnalyzing(_B b0) {
  final b = _evWithDur(b0, 4);
  final pw = _evSize(b, 'width', 0.26, b.w, limit: 1);
  final ph = pw * 0.2;
  final x = b.f('x', b.w / 2, b.w), y = b.f('y', b.h * 0.8, b.h);
  final color = b.str('color', '#F2C230');
  final from = b.n('from', 0).clamp(0, 100).toDouble(), to = b.n('to', 100).clamp(0, 100).toDouble();
  final t0 = b.start + 0.35;
  final time = b.c['time'] is num ? math.max(0.2, b.n('time', 2.5)) : math.max(0.4, b.dur - 1.1);
  final tDone = t0 + time;
  final pad = ph * 0.2;
  final fs = ph * 0.26;
  final cmds = b.group('Analyzing Bar', x: x, y: y);
  cmds.add(b.shape('panel', 'rect', pw, ph, 0, 0, fill: '#EB0E1013', stroke: '#33FFFFFF', strokeWidth: 1.5, corner: ph * 0.16));
  cmds.add(b.fx(b.id('panel'), 'shadow', {'distance': 10, 'blur': 22, 'opacity': 55}));

  // Pulsing status lamp.
  final ty = -ph / 2 + pad + fs * 0.6;
  final lamp = b.id('lamp');
  cmds.add(b.shape('lamp', 'ellipse', fs * 0.5, fs * 0.5, -pw / 2 + pad + fs * 0.25, ty, fill: color));
  cmds.add(b.fx(lamp, 'glow', {'amount': 60, 'radius': 10}));
  var pulses = 0;
  for (var tt = b.start; tt < b.end - 0.1 && pulses < 40; tt += 0.8) {
    cmds.add(_evKf(lamp, 'opacity', tt, 100, 'easy_ease'));
    cmds.add(_evKf(lamp, 'opacity', tt + 0.4, 30, 'easy_ease'));
    pulses++;
  }

  // Label (optionally replaced by a "done" label when the bar is full).
  final label = b.str('label', 'ANALYZING').toUpperCase();
  final done = b.str('done', '').toUpperCase();
  final lw = pw * 0.66;
  final lx = -pw / 2 + pad + fs * 0.95 + lw / 2;
  final swap = done.isNotEmpty && tDone < b.end - 0.15;
  cmds.add({
    ...b.text('label', '$label…', lw, fs * 1.4, lx, ty, fs, color: '#E9E6DF', weight: 700, align: 'left'),
    'font': 'Poppins', 'letter_spacing': fs * 0.12,
    if (swap) 'duration': math.max(0.1, tDone - b.start),
  });
  if (swap) {
    cmds.add({
      ...b.text('done', done, lw, fs * 1.4, lx, ty, fs, color: color, weight: 800, align: 'left'),
      'font': 'Poppins', 'letter_spacing': fs * 0.12, 'start': tDone, 'duration': math.max(0.1, b.end - tDone),
      'animator': 'typewriter', 'anim_duration': 0.3,
    });
  }
  cmds.add({
    ...b.text('pct', '', fs * 4.2, fs * 1.4, pw / 2 - pad - fs * 2.1, ty, fs, color: '#FFFFFF', weight: 700, align: 'right'),
    'name': 'Percent', 'font': 'Roboto Mono',
    'counter': {'from': from, 'to': to, 'decimals': 0, 'prefix': '', 'suffix': '%', 'delay': t0 - b.start, 'duration': time},
  });

  // Track, ticks and the bar growing from its left edge.
  final tw = pw - pad * 2, th = ph * 0.1;
  final by = ph / 2 - pad - th / 2;
  cmds.add(b.shape('track', 'rect', tw, th, 0, by, fill: '#2BFFFFFF', corner: th / 2));
  cmds.add(_evRings(b, 'ticks', [
    for (int i = 0; i <= 10; i++) [-tw / 2 + tw * i / 10, by - th * 1.25, -tw / 2 + tw * i / 10, by - th * (i % 5 == 0 ? 0.55 : 0.85)],
  ], stroke: '#4DFFFFFF', width: 1.3, name: 'Ticks'));
  final bar = b.id('bar');
  cmds.add(b.shape('bar', 'rect', tw, th, 0, by, fill: color, corner: th / 2));
  cmds.add(b.setp(bar, 'anchor', [0, th / 2, 0]));
  cmds.add(b.setp(bar, 'position', [-tw / 2, by, 0]));
  cmds.add(_evKf(bar, 'scale', t0, [math.max(0.5, from), 100, 100], 'linear'));
  cmds.add(_evKf(bar, 'scale', tDone, [math.max(0.5, to), 100, 100]));
  cmds.add(b.fx(bar, 'glow', {'amount': 35, 'radius': 8}));
  return _evFinish(b, cmds, enter: 'pop', exit: 'pop');
}

// ---------------------------------------------------------------- flag_head

/// Faceless figure: a person cut-out with a round flag over the face and a
/// paper name plate.
List<Map<String, dynamic>> _v4eFlagHead(_B b0, Project p) {
  final b = _evWithDur(b0, 5);
  final side = b.str('side', 'center');
  final ph = _evSize(b, 'height', 0.72, b.h);
  final x = b.f('x', b.w * (side == 'left' ? 0.26 : (side == 'right' ? 0.74 : 0.5)), b.w);
  final y = b.f('y', b.h * 0.99 - ph / 2, b.h);
  final flip = b.flag('flip', false);
  final m = b.mediaOf(p, 'person') ?? b.mediaOf(p, 'media');
  final cmds = b.group('Flag Head', x: x, y: y);
  final double pw;
  if (m != null) {
    pw = ph * m.width / math.max(1, m.height);
    final s = ph / math.max(1, m.height) * 100;
    cmds.add({...b.media('person', m, 0, 0, heightPx: ph), 'scale': [flip ? -s : s, s, 100], 'name': 'Person'});
    if (b.flag('mono', false)) cmds.add(b.fx(b.id('person'), 'mono', {'amount': 100}));
  } else {
    // Placeholder: a plain dark bust (neck + shoulders), no face.
    pw = ph * 0.5;
    cmds.add({
      ..._evPoly(b, 'person', [
        [-pw * 0.11, -ph * 0.34], [pw * 0.11, -ph * 0.34], [pw * 0.13, -ph * 0.25], [pw * 0.4, -ph * 0.2], [pw * 0.5, -ph * 0.06],
        [pw * 0.5, ph * 0.5], [-pw * 0.5, ph * 0.5], [-pw * 0.5, -ph * 0.06], [-pw * 0.4, -ph * 0.2], [-pw * 0.13, -ph * 0.25],
      ], '#2C2E33', smooth: true),
      'fill2': '#0F1012', 'name': 'Person',
    });
  }
  cmds.add(b.fx(b.id('person'), 'shadow', {'distance': 14, 'blur': 26, 'opacity': 50}));

  // Flag disc over the face.
  final head = b.vec('head', [0.5, 0.12]);
  final hx = (head[0] - 0.5) * pw * (flip ? -1 : 1), hy = (head[1] - 0.5) * ph;
  final fd = _evSize(b, 'flag_size', 0.25, ph);
  final tF = b.start + 0.3;
  final du = math.max(0.1, b.end - tF);
  cmds.addAll(b.nul('head', hx, hy, st: tF, du: du, name: 'Flag head'));
  final hd = b.id('head');
  Map<String, dynamic> inHead(Map<String, dynamic> c) => {...c, 'parent': hd, 'start': tF, 'duration': du};
  cmds.add(inHead(b.shape('disc', 'ellipse', fd * 0.99, fd * 0.99, 0, 0, fill: '#22242A')));
  cmds.add(b.fx(b.id('disc'), 'shadow', {'distance': fd * 0.06, 'blur': 18, 'opacity': 55}));
  final fm = b.mediaOf(p, 'flag_media');
  final country = b.str('flag', 'IN');
  final design = fm == null ? Flags.find(country) : null;
  if (fm != null) {
    cmds.addAll(_v4eCrop(b, 'flag', fm, 0, 0, fd, fd, shape: 'ellipse', parent: hd, st: tF, du: du, feather: 1));
  } else if (design != null) {
    final matte = b.id('clip');
    cmds.add(inHead({...b.shape('clip', 'ellipse', fd, fd, 0, 0, fill: '#FFFFFF'), 'name': 'Flag circle'}));
    final k = fd / 100;
    var q = 0;
    for (final part in design.parts) {
      final id = b.id('f${q++}');
      cmds.add({
        'op': 'add_layer', 'type': 'shape', 'id': id, 'parent': hd, 'start': tF, 'duration': du, 'name': '${design.name} ${part.color}',
        'rings': [for (final r in part.rings) [for (int i = 0; i < r.length; i++) (r[i] - 50) * k]], 'closed': true,
        'fill': part.color, 'stroke': 'none', 'stroke_width': 0,
      });
      cmds.add({'op': 'update_layer', 'layer': id, 'matte': {'layer': matte, 'mode': 'alpha'}});
    }
  } else {
    final code = Flags.codeFor(country);
    cmds.add(inHead(b.shape('flag', 'ellipse', fd, fd, 0, 0, fill: b.str('color', '#3A4460'), fill2: '#1A2030')));
    cmds.add(inHead({...b.text('code', code, fd, fd * 0.5, 0, 0, fd * 0.32, color: '#FFFFFF', weight: 900), 'font': 'Poppins'}));
  }
  // Soft shading so the disc reads as an object, not a sticker.
  cmds.add(inHead(b.shape('shade', 'ellipse', fd, fd, 0, 0, fill: '#00000000', fill2: '#5C000000')));
  cmds.add(inHead(b.shape('gloss', 'ellipse', fd * 0.78, fd * 0.4, 0, -fd * 0.23, fill: '#30FFFFFF', fill2: '#00FFFFFF')));
  cmds.add(inHead(b.shape('ring', 'ellipse', fd, fd, 0, 0, fill: 'none', stroke: b.str('ring', '#F4F1EA'), strokeWidth: fd * 0.045)));
  cmds.add(_evKf(hd, 'scale', tF, [5, 5, 100], _evBack));
  cmds.add(_evKf(hd, 'scale', tF + 0.4, [100, 100, 100]));

  // Paper name plate (+ small role tag under it).
  final name = b.str('name', '');
  if (name.isNotEmpty) {
    final fs = b.f('name_size', b.h * 0.04, b.h);
    final tw = math.max(fs * 4, name.length * fs * 0.68 + fs * 1.6);
    final py = ph * b.n('plate_y', 0.27);
    final t1 = b.start + 0.5;
    final d1 = math.max(0.1, b.end - t1);
    cmds.addAll(b.nul('plate', 0, py, st: t1, du: d1, name: 'Name plate'));
    final pl = b.id('plate');
    cmds.add(b.setp(pl, 'rotation', [0, 0, b.n('plate_tilt', -1.5)]));
    Map<String, dynamic> inPlate(Map<String, dynamic> c) => {...c, 'parent': pl, 'start': t1, 'duration': d1};
    cmds.add(inPlate(b.shape('plate_bg', 'rect', tw, fs * 1.75, 0, 0, fill: '#F4F1EA', fill2: '#E2DCCD', corner: fs * 0.08)));
    cmds.add(b.fx(b.id('plate_bg'), 'paper', {'amount': 30}));
    cmds.add(b.fx(b.id('plate_bg'), 'shadow', {'distance': 8, 'blur': 14, 'opacity': 55}));
    cmds.add(inPlate({...b.text('name', name.toUpperCase(), tw, fs * 1.75, 0, 0, fs, color: '#141414', weight: 900), 'font': 'Poppins'}));
    final role = b.str('role', '');
    if (role.isNotEmpty) {
      final rs = fs * 0.5;
      final rwd = role.length * rs * 0.72 + rs * 1.6;
      cmds.add(inPlate(b.shape('role_bg', 'rect', rwd, rs * 1.8, 0, fs * 1.55, fill: b.str('role_color', '#B3121E'), corner: rs * 0.12)));
      cmds.add(inPlate({...b.text('role', role.toUpperCase(), rwd, rs * 1.8, 0, fs * 1.55, rs, color: '#FFFFFF', weight: 800), 'font': 'Poppins'}));
    }
    cmds.add(_evKf(pl, 'scale', t1, [1, 100, 100], _evExpoOut));
    cmds.add(_evKf(pl, 'scale', t1 + 0.32, [100, 100, 100]));
  }

  // Rises in from below the frame, slow push, sinks back out.
  final off = b.h - (y - ph / 2) + ph * 0.1;
  cmds.add(_evKf(b.g, 'position', b.start, [x, y + off, 0], _evExpoOut));
  cmds.add(_evKf(b.g, 'position', b.start + 0.55, [x, y, 0], 'linear'));
  if (b.str('exit', 'sink') == 'sink') {
    final t0 = math.max(b.start + 0.7, b.end - 0.4);
    cmds.add(_evKf(b.g, 'position', t0, [x, y - b.h * 0.008, 0], _evExpoIn));
    cmds.add(_evKf(b.g, 'position', math.max(t0 + 0.1, b.end - 0.02), [x, y + off, 0]));
  } else {
    cmds.add(_evKf(b.g, 'position', b.end, [x, y - b.h * 0.008, 0]));
  }
  cmds.addAll(_v4eDrift(b, 3));
  return _evFinish(b, cmds, enter: 'none', exit: null);
}

// ---------------------------------------------------------------- hand_prop

/// A hand cut-out entering from a frame edge on an arc; its fingertip lands on
/// a point / layer with a small overshoot, a contact shadow under it.
List<Map<String, dynamic>> _v4eHandProp(_B b0, Project p) {
  final b = _evWithDur(b0, 4);
  final comp = p.editComp;
  final edge = b.str('from', 'left');
  final size = _evSize(b, 'size', 0.55, b.h);
  var tx = b.f('x', b.w * 0.5, b.w), ty = b.f('y', b.h * 0.5, b.h);
  final tid = b.c['target'];
  if (tid is String) {
    final pt = _screenPointOf(comp, tid, b.start, b.vec('at', [0.5, 0.5]));
    if (pt != null) {
      tx = pt[0];
      ty = pt[1];
    }
  }
  final dir = switch (edge) {
    'right' => [-1.0, 0.0],
    'top' => [0.0, 1.0],
    'bottom' => [0.0, -1.0],
    _ => [1.0, 0.0],
  };
  final base = (edge == 'top' ? 90.0 : (edge == 'bottom' ? -90.0 : 0.0)) + b.n('angle', 0);
  final f = edge == 'right' ? -1.0 : 1.0; // mirrored image when it comes from the right
  final reach = (edge == 'right' ? b.w - tx : (edge == 'top' ? ty : (edge == 'bottom' ? b.h - ty : tx))) + size * 1.25;
  final sx = tx - dir[0] * reach, sy = ty - dir[1] * reach;
  final bend = b.n('bend', 0.2) * reach * (edge == 'right' || edge == 'top' ? -1 : 1);
  final travel = math.max(0.2, b.n('travel', 0.7));
  final tArr = b.start + math.min(travel, b.dur * 0.4);
  final carry = b.flag('carry', false);
  final retreat = b.str('exit', carry ? 'none' : 'retreat') == 'retreat';
  final tOut = retreat ? math.max(tArr + 0.4, b.end - 0.45) : b.end;

  final cmds = b.group('Hand Prop', x: tx, y: ty);
  cmds.add({'op': 'update_layer', 'layer': b.g, 'path': {'from': [sx, sy], 'to': [tx, ty], 'bend': bend}});
  cmds.add(b.setp(b.g, 'position', [0, 0, 0]));
  cmds.add(_evKf(b.g, 'path_progress', b.start, 0, _evExpoOut));
  cmds.add(_evKf(b.g, 'path_progress', tArr, 100, 'linear'));
  // Settle: a small push past the point, then back; slow drift afterwards.
  final push = size * 0.035;
  cmds.add(_evKf(b.g, 'position', tArr - 0.1, [0, 0, 0], 'ease_out'));
  cmds.add(_evKf(b.g, 'position', tArr + 0.07, [dir[0] * push, dir[1] * push, 0], 'easy_ease'));
  cmds.add(_evKf(b.g, 'position', tArr + 0.36, [0, 0, 0], 'linear'));
  cmds.add(_evKf(b.g, 'position', math.max(tArr + 0.46, tOut), [-dir[0] * push * 0.5, -dir[1] * push * 0.5, 0]));
  cmds.add(_evKf(b.g, 'rotation', b.start, [0, 0, base + 14 * f], _evExpoOut));
  cmds.add(_evKf(b.g, 'rotation', tArr, [0, 0, base - 2.5 * f], 'easy_ease'));
  cmds.add(_evKf(b.g, 'rotation', tArr + 0.32, [0, 0, base], 'linear'));
  cmds.add(_evKf(b.g, 'rotation', math.max(tArr + 0.42, tOut), [0, 0, base + 1.2 * f], _evExpoIn));
  if (retreat) {
    final tEnd = math.max(tOut + 0.1, b.end - 0.02);
    cmds.add(_evKf(b.g, 'path_progress', tOut, 100, _evExpoIn));
    cmds.add(_evKf(b.g, 'path_progress', tEnd, 0));
    cmds.add(_evKf(b.g, 'rotation', tEnd, [0, 0, base + 10 * f]));
  }

  // Contact shadow where the fingers touch the surface.
  if (b.flag('contact_shadow', true)) {
    cmds.addAll(_v4eSoft(b, 'contact', -size * 0.1 * f, size * 0.05, size * 0.5, size * 0.17, '#80000000', 28, name: 'Contact shadow'));
    final cs = b.id('contact');
    cmds.add(_evKf(cs, 'opacity', b.start, 0, 'ease_in'));
    cmds.add(_evKf(cs, 'opacity', tArr, 100, 'linear'));
    if (retreat) {
      cmds.add(_evKf(cs, 'opacity', tOut, 100, 'ease_out'));
      cmds.add(_evKf(cs, 'opacity', tOut + 0.2, 0));
    }
  }

  final hm = b.mediaOf(p, 'hand') ?? b.mediaOf(p, 'media');
  if (hm != null) {
    // The cut-out points RIGHT in its file; "tip" = fingertip (fx, fy) in it.
    final tip = b.vec('tip', [0.96, 0.5]);
    final s = size / math.max(1, math.max(hm.width, hm.height)) * 100;
    final iw = hm.width * s / 100, ih = hm.height * s / 100;
    cmds.add({...b.media('hand', hm, (0.5 - tip[0]) * iw * f, (0.5 - tip[1]) * ih), 'scale': [s * f, s, 100], 'name': 'Hand'});
  } else {
    // Placeholder: a dark sleeve-and-hand silhouette with a shirt cuff.
    final u = size * 0.72;
    List<List<double>> k(List<List<double>> pts) => [for (final q in pts) [q[0] * u * f, q[1] * u]];
    cmds.add({
      ..._evPoly(b, 'hand', k([
        [0, 0], [-0.16, -0.036], [-0.21, -0.07], [-0.42, -0.09], [-0.52, -0.078], [-1.4, -0.11], [-1.4, 0.135],
        [-0.52, 0.105], [-0.31, 0.14], [-0.2, 0.1], [-0.17, 0.036], [-0.02, 0.03],
      ]), '#1B1C20', smooth: true),
      'fill2': '#0B0B0D', 'name': 'Hand',
    });
    cmds.add({..._evPoly(b, 'cuff', k([[-0.585, -0.088], [-0.5, -0.082], [-0.5, 0.108], [-0.585, 0.118]]), '#E7E3DA'), 'name': 'Cuff'});
  }
  cmds.add(b.fx(b.id('hand'), 'shadow', {'distance': size * 0.045, 'angle': 70, 'blur': 26, 'opacity': 50}));
  cmds.add(b.fx(b.id('hand'), 'motion_blur', {'amount': 50}));

  // carry: the target layer travels in with the hand (it ends where it was).
  if (carry && tid is String) {
    final tl = comp.layerById(tid);
    if (tl != null && tl.parentId == null && !tl.prop(Props.position).isAnimated && !tl.prop(Props.rotation).isAnimated) {
      final pp = tl.prop(Props.position).valueAt(b.start), rr = tl.prop(Props.rotation).valueAt(b.start);
      final a = -base * math.pi / 180;
      final dx = pp[0] - tx, dy = pp[1] - ty;
      cmds.add({'op': 'update_layer', 'layer': tid, 'parent': b.g});
      cmds.add(b.setp(tid, 'position', [dx * math.cos(a) - dy * math.sin(a), dx * math.sin(a) + dy * math.cos(a), pp[2]]));
      cmds.add(b.setp(tid, 'rotation', [rr[0], rr[1], rr[2] - base]));
    }
  }
  return _evFinish(b, cmds, enter: 'none', exit: null);
}

// --------------------------------------------------------------- held_photo

/// Polaroid with a caption, held by a hand, brought into frame and held with a
/// slow drift.
List<Map<String, dynamic>> _v4eHeldPhoto(_B b0, Project p) {
  final b = _evWithDur(b0, 5);
  final pw = _evSize(b, 'width', 0.24, b.w, limit: 1);
  final border = pw * 0.06, winH = pw * 1.02, capH = pw * 0.24;
  final fw = pw + border * 2, fh = border + winH + capH;
  final x = b.f('x', b.w * 0.5, b.w), y = b.f('y', b.h * 0.45, b.h);
  final tilt = b.n('tilt', -5);
  final from = b.str('from', 'bottom');
  final cmds = b.group('Held Photo', x: x, y: y, tilt: tilt);
  final frame = b.id('frame');
  cmds.add(b.shape('frame', 'rect', fw, fh, 0, 0, fill: '#F7F4EC', fill2: '#E8E3D5', corner: fw * 0.012));
  cmds.add(b.fx(frame, 'paper', {'amount': 30}));
  cmds.add(b.fx(frame, 'shadow', {'distance': 20, 'blur': 30, 'opacity': 60}));
  cmds.add(b.fx(frame, 'motion_blur', {'amount': 50}));
  final wy = -fh / 2 + border + winH / 2;
  final m = b.mediaOf(p, 'media') ?? b.mediaOf(p, 'photo');
  if (m != null) {
    cmds.addAll(_v4eCrop(b, 'photo', m, 0, wy, pw, winH));
    if (b.flag('mono', false)) cmds.add(b.fx(b.id('photo'), 'mono', {'amount': 100}));
  } else {
    cmds.add(b.shape('photo', 'rect', pw, winH, 0, wy, fill: '#3C3F46', fill2: '#15161A'));
  }
  cmds.add(b.shape('recess', 'rect', pw, winH, 0, wy, fill: 'none', stroke: '#38000000', strokeWidth: 2));
  cmds.add(b.shape('sheen', 'rect', pw, winH * 0.45, 0, wy - winH * 0.275, fill: '#1FFFFFFF', fill2: '#00FFFFFF'));

  final caption = b.str('caption', '');
  final capY = fh / 2 - capH / 2;
  if (caption.isNotEmpty) {
    final t1 = b.start + 0.75;
    if (b.str('caption_style', 'marker') == 'strip') {
      final fs = math.min(capH * 0.34, pw * 0.86 / math.max(1, caption.length * 0.7));
      final sw = math.min(pw * 0.96, caption.length * fs * 0.7 + fs * 1.6);
      cmds.add(b.shape('strip', 'rect', sw, fs * 1.8, 0, capY, fill: '#151515', corner: fs * 0.08));
      cmds.add(b.setp(b.id('strip'), 'rotation', [0, 0, 1.2]));
      cmds.add({...b.text('cap', caption.toUpperCase(), sw, fs * 1.8, 0, capY, fs, color: '#F4F1EA', weight: 800), 'font': 'Poppins'});
      cmds.add(b.setp(b.id('cap'), 'rotation', [0, 0, 1.2]));
    } else {
      final fs = math.min(capH * 0.44, pw * 0.9 / math.max(1, caption.length * 0.6));
      cmds.add({
        ...b.text('cap', caption, pw, capH * 0.9, 0, capY, fs, color: b.str('ink', '#1E1E22'), weight: 400),
        'font': 'Permanent Marker', 'start': t1, 'duration': math.max(0.1, b.end - t1), 'animator': 'write_on', 'anim_duration': 0.5,
      });
    }
  }

  // The hand: grips the edge it comes from, thumb over the frame.
  final grip = switch (from) {
    'left' => [-fw / 2 + border * 2.2, fh * 0.12, 90.0],
    'right' => [fw / 2 - border * 2.2, fh * 0.12, -90.0],
    _ => [0.0, fh / 2 - capH * 0.35, 0.0],
  };
  cmds.addAll(b.nul('grip', grip[0], grip[1], name: 'Hand'));
  final gp = b.id('grip');
  cmds.add(b.setp(gp, 'rotation', [0, 0, grip[2]]));
  final hm = b.mediaOf(p, 'hand');
  if (hm != null) {
    // The cut-out comes from BELOW in its file; "grip" = thumb tip (fx, fy) in it.
    final gpt = b.vec('grip', [0.5, 0.1]);
    final hh = fh * b.n('hand_size', 1.0);
    final hw = hh * hm.width / math.max(1, hm.height);
    cmds.add({...b.media('hand', hm, (0.5 - gpt[0]) * hw, (0.5 - gpt[1]) * hh, heightPx: hh, parent: gp), 'name': 'Hand'});
  } else {
    final u = fw;
    cmds.add({
      ..._evPoly(b, 'hand', [
        [-0.07 * u, 0.06 * u], [-0.03 * u, -0.02 * u], [0.03 * u, -0.03 * u], [0.08 * u, 0.05 * u], [0.12 * u, 0.3 * u],
        [0.36 * u, 0.5 * u], [0.42 * u, 1.6 * u], [-0.34 * u, 1.6 * u], [-0.3 * u, 0.55 * u], [-0.12 * u, 0.32 * u],
      ], '#1B1C20', parent: gp, smooth: true),
      'fill2': '#0B0B0D', 'name': 'Hand',
    });
  }
  cmds.add(b.fx(b.id('hand'), 'shadow', {'distance': 10, 'angle': 70, 'blur': 18, 'opacity': 50}));

  // Brought in on a swing, slow drift, taken away.
  final off = switch (from) {
    'left' => [-b.w, b.h * 0.1],
    'right' => [b.w, b.h * 0.1],
    _ => [b.w * 0.05, b.h],
  };
  final leave = b.str('exit', 'retreat') == 'retreat';
  final tOut = leave ? math.max(b.start + 1.2, b.end - 0.45) : b.end;
  cmds.add(_evKf(b.g, 'position', b.start, [x + off[0], y + off[1], 0], _evExpoOut));
  cmds.add(_evKf(b.g, 'position', b.start + 0.75, [x, y, 0], 'linear'));
  cmds.add(_evKf(b.g, 'position', tOut, [x - b.w * 0.006, y - b.h * 0.012, 0], _evExpoIn));
  cmds.add(_evKf(b.g, 'rotation', b.start, [0, 0, tilt + 12], _evExpoOut));
  cmds.add(_evKf(b.g, 'rotation', b.start + 0.6, [0, 0, tilt - 2], 'easy_ease'));
  cmds.add(_evKf(b.g, 'rotation', b.start + 0.95, [0, 0, tilt], 'linear'));
  cmds.add(_evKf(b.g, 'rotation', tOut, [0, 0, tilt + 1.5], _evExpoIn));
  if (leave) {
    final tEnd = math.max(tOut + 0.1, b.end - 0.02);
    cmds.add(_evKf(b.g, 'position', tEnd, [x + off[0], y + off[1], 0]));
    cmds.add(_evKf(b.g, 'rotation', tEnd, [0, 0, tilt + 10]));
  }
  return _evFinish(b, cmds, enter: 'none', exit: null);
}

// --------------------------------------------------------------- light_door

/// A doorway of light opening in darkness, a silhouette standing in it, and a
/// year / label beside it.
List<Map<String, dynamic>> _v4eLightDoor(_B b0, Project p) {
  final b = _evWithDur(b0, 5);
  final year = b.str('year', ''), label = b.str('label', '');
  final hasText = year.isNotEmpty || label.isNotEmpty;
  final side = b.str('text_side', 'right');
  final dh = _evSize(b, 'height', 0.62, b.h);
  final dw = dh * b.n('aspect', 0.44);
  final x = b.f('x', b.w * (hasText ? (side == 'left' ? 0.66 : 0.34) : 0.5), b.w);
  final y = b.f('y', b.h * 0.82, b.h); // floor line = bottom of the door
  final color = b.str('color', '#FFF1D2');
  final cmds = <Map<String, dynamic>>[];
  final bd = b.str('backdrop', '#000000');
  if (bd != 'none') cmds.add(b.backdrop('bd', bd.startsWith('#') ? bd : '#000000', name: 'Darkness'));
  cmds.addAll(b.group('Light Door', x: x, y: y));
  cmds.addAll(_v4eDrift(b, 7));

  final tO = b.start + 0.25;
  final open = math.max(0.2, math.min(b.n('open', 1.6), b.dur * 0.5));
  final close = b.str('exit', 'close') == 'close';
  final tC = math.max(tO + open + 0.2, b.end - 0.5);

  cmds.addAll(_v4eSoft(b, 'halo', 0, -dh * 0.5, dw * 3.4, dh * 1.5, _alpha(color, 0x30), 90, name: 'Light halo'));
  final halo = b.id('halo');
  cmds.add(_evKf(halo, 'opacity', tO, 0, _evGlide));
  cmds.add(_evKf(halo, 'opacity', tO + open, 100, 'linear'));
  if (close) {
    cmds.add(_evKf(halo, 'opacity', tC, 100, 'ease_in'));
    cmds.add(_evKf(halo, 'opacity', b.end - 0.02, 0));
  }

  // The opening: a null at the hinge, scaled in X (a slit of light first).
  final hinge = b.str('hinge', 'center');
  final hx = hinge == 'left' ? -dw / 2 : (hinge == 'right' ? dw / 2 : 0.0);
  cmds.addAll(b.nul('door', hx, 0, name: 'Door opening'));
  final dn = b.id('door');
  Map<String, dynamic> inDoor(Map<String, dynamic> c) => {...c, 'parent': dn};
  final sp = dh * 0.55;
  cmds.add(inDoor({
    ..._evPoly(b, 'spill', [[-hx - dw / 2, 0], [-hx + dw / 2, 0], [-hx + dw * 1.6, sp], [-hx - dw * 1.6, sp]], _alpha(color, 0x90)),
    'fill2': _alpha(color, 0), 'name': 'Light on the floor',
  }));
  cmds.add(b.fx(b.id('spill'), 'blur', {'amount': 16}));
  cmds.add(inDoor({...b.shape('light', 'rect', dw, dh, -hx, -dh / 2, fill: '#FFFFFF', fill2: color), 'name': 'Doorway'}));
  cmds.add(b.fx(b.id('light'), 'glow', {'amount': 85, 'radius': 46}));
  cmds.add(_evKf(dn, 'scale', tO, [1.4, 100, 100], _evGlide));
  cmds.add(_evKf(dn, 'scale', tO + open, [100, 100, 100], 'linear'));
  if (close) {
    cmds.add(_evKf(dn, 'scale', tC, [100, 100, 100], _evExpoIn));
    cmds.add(_evKf(dn, 'scale', b.end - 0.02, [0.6, 100, 100]));
  }

  // Silhouette in the doorway (black: it only reads against the light) and its long shadow.
  final sh = dh * b.n('figure', 0.8);
  cmds.add({
    ..._evPoly(b, 'cast', [[-sh * 0.1, 0], [sh * 0.1, 0], [sh * 0.34, sp], [-sh * 0.34, sp]], '#D9000000'),
    'fill2': '#00000000', 'name': 'Cast shadow',
  });
  cmds.add(b.fx(b.id('cast'), 'blur', {'amount': 12}));
  final sm = b.mediaOf(p, 'silhouette') ?? b.mediaOf(p, 'media');
  if (sm != null) {
    cmds.add({...b.media('figure', sm, 0, -sh / 2, heightPx: sh), 'name': 'Silhouette'});
    cmds.add(b.fx(b.id('figure'), 'silhouette', {'color': '#000000', 'glow': 0}));
  } else if (b.c['silhouette'] != false) {
    cmds.add({
      ..._evPoly(b, 'figure', [
        [-sh * 0.115, -sh * 0.8], [sh * 0.115, -sh * 0.8], [sh * 0.15, -sh * 0.42], [sh * 0.125, 0], [-sh * 0.125, 0], [-sh * 0.15, -sh * 0.42],
      ], '#000000', smooth: true),
      'name': 'Silhouette',
    });
    cmds.add(b.shape('figure_head', 'ellipse', sh * 0.125, sh * 0.15, 0, -sh * 0.9, fill: '#000000'));
  }

  // Year and label fading up as the door opens.
  if (hasText) {
    final tT = tO + open * 0.55;
    final dT = math.max(0.1, b.end - tT);
    final fs = b.f('year_size', b.h * 0.17, b.h);
    final yw = math.max(fs * 2, year.length * fs * 0.6 + fs * 0.4);
    final ls = fs * 0.2;
    final lw = math.max(yw, label.length * ls * 0.95 + ls * 2);
    final sgn = side == 'left' ? -1.0 : 1.0;
    final align = side == 'left' ? 'right' : 'left';
    final edge = sgn * (dw / 2 + b.w * 0.07);
    final cyT = -dh * 0.56;
    if (year.isNotEmpty) {
      cmds.add({
        ...b.text('year', year, yw, fs * 1.25, edge + sgn * yw / 2, cyT, fs, color: color, weight: 900, align: align),
        'font': 'Anton', 'start': tT, 'duration': dT, 'animator': 'fade_up', 'anim_duration': 0.7,
      });
      cmds.add(b.fx(b.id('year'), 'glow', {'amount': 30, 'radius': 16}));
      if (close) cmds.add({'op': 'animate_out', 'layer': b.id('year'), 'preset': 'fade', 'duration': 0.4});
    }
    if (label.isNotEmpty) {
      final tL = tT + 0.35;
      cmds.add({
        ...b.text('label', label.toUpperCase(), lw, ls * 1.6, edge + sgn * lw / 2, cyT + (year.isEmpty ? 0 : fs * 0.78), ls, color: '#CFC7B6', weight: 600, align: align),
        'font': 'Poppins', 'letter_spacing': ls * 0.3, 'start': tL, 'duration': math.max(0.1, b.end - tL),
        'animator': 'typewriter_soft', 'anim_duration': 0.6,
      });
      if (close) cmds.add({'op': 'animate_out', 'layer': b.id('label'), 'preset': 'fade', 'duration': 0.4});
    }
  }
  if (b.flag('dust', true)) cmds.addAll(b.atmos('dust', 'dust', amount: 22, speed: 0.3, opacity: 55));
  return _evFinish(b, cmds, enter: 'none', exit: null);
}

// ----------------------------------------------------------- newspaper_page

/// A built newspaper page: masthead, date line, headline, photo slot, columns
/// of greeked copy, an optional readable strip that gets highlighted, a source
/// tag; aged newsprint with a fold, a second sheet under it and a 3D settle.
List<Map<String, dynamic>> _v4eNewspaper(_B b0, Project p) {
  final b = _evWithDur(b0, 6);
  final pw = b.c['width'] is num ? _evSize(b, 'width', 0.42, b.w, limit: 1) : math.min(b.w * 0.44, b.h * 0.86 / 1.36);
  final ph = pw * 1.36;
  final x = b.f('x', b.w * 0.5, b.w), y = b.f('y', b.h * 0.5, b.h);
  final tilt = b.n('tilt', -2.5);
  final seed = _evSeed(b.root);
  const ink = '#1B1915';
  final cmds = <Map<String, dynamic>>[];
  final bd = b.str('backdrop', 'none');
  if (bd != 'none') cmds.addAll(_evBackdrop(b, bd));
  cmds.addAll(b.group('Newspaper Page', x: x, y: y, tilt: tilt));

  // Paper: a sheet underneath, the page, a fold across it.
  cmds.add(b.shape('under', 'rect', pw, ph, pw * 0.012, ph * 0.008, fill: '#D6CDB4'));
  cmds.add(b.setp(b.id('under'), 'rotation', [0, 0, 1.6]));
  cmds.add(b.fx(b.id('under'), 'shadow', {'distance': 24, 'blur': 34, 'opacity': 60}));
  final sheet = b.id('sheet');
  cmds.add(b.shape('sheet', 'rect', pw, ph, 0, 0, fill: b.str('paper', '#ECE5D2'), fill2: _shade(_evOpaque(b.str('paper', '#ECE5D2')), 0.93)));
  cmds.add(b.fx(sheet, 'paper', {'amount': 60}));
  cmds.add(b.fx(sheet, 'shadow', {'distance': 5, 'blur': 9, 'opacity': 35}));

  final mg = pw * 0.055, iw = pw - mg * 2, left = -pw / 2 + mg;
  final heavy = <List<double>>[], thin = <List<double>>[];
  var cy = -ph / 2 + mg;

  final mast = b.str('masthead', 'THE DAILY RECORD');
  // v4-fix: bold Playfair caps are ~0.75 em wide; 0.62 wrapped long mastheads.
  final mfs = math.min(pw * 0.09, iw / math.max(1.0, mast.length * 0.8));
  cmds.add({...b.text('mast', mast, iw, mfs * 1.3, 0, cy + mfs * 0.62, mfs, color: ink, weight: 900), 'font': 'Playfair Display'});
  cy += mfs * 1.34;
  heavy.add([left, cy, left + iw, cy]);
  thin.add([left, cy + pw * 0.009, left + iw, cy + pw * 0.009]);
  cy += pw * 0.02;
  final date = b.str('date', ''), edition = b.str('edition', '');
  final dfs = pw * 0.02;
  if (date.isNotEmpty) {
    cmds.add({...b.text('date', date.toUpperCase(), iw * 0.6, dfs * 1.5, left + iw * 0.3, cy + dfs * 0.7, dfs, color: ink, weight: 700, align: 'left'), 'font': 'Playfair Display'});
  }
  if (edition.isNotEmpty) {
    cmds.add({...b.text('edition', edition.toUpperCase(), iw * 0.4, dfs * 1.5, left + iw * 0.8, cy + dfs * 0.7, dfs, color: ink, weight: 700, align: 'right'), 'font': 'Playfair Display'});
  }
  cy += dfs * 1.6;
  thin.add([left, cy, left + iw, cy]);
  cy += pw * 0.024;

  final head = b.str('headline', 'Headline goes here');
  final hfs = b.c['headline_size'] is num ? _evSize(b, 'headline_size', 0.074, pw, limit: 1) : pw * 0.074;
  final hh = _v4eLines(head, hfs, iw, 0.5) * hfs * 1.14;
  cmds.add({...b.text('head', head, iw, hh, 0, cy + hh / 2, hfs, color: ink, weight: 900, align: 'left'), 'font': 'DM Serif Display'});
  cy += hh + pw * 0.014;
  final sub = b.str('subhead', '');
  if (sub.isNotEmpty) {
    final sfs = pw * 0.03;
    final shh = _v4eLines(sub, sfs, iw, 0.48) * sfs * 1.3;
    cmds.add({...b.text('sub', sub, iw, shh, 0, cy + shh / 2, sfs, color: '#3A362E', weight: 500, align: 'left'), 'font': 'Playfair Display', 'italic': true});
    cy += shh + pw * 0.012;
  }
  thin.add([left, cy, left + iw, cy]);
  cy += pw * 0.022;

  // Body: columns of greeked copy, a photo over the first column(s).
  final cols = b.n('columns', 3).round().clamp(2, 5).toInt();
  final gap = pw * 0.03, cw = (iw - gap * (cols - 1)) / cols;
  final lead = pw * 0.0165;
  final bottom = ph / 2 - mg;
  final hasPhoto = b.c['photo'] != false;
  final photoCols = math.min(cols - 1, 2);
  final photoW = cw * photoCols + gap * (photoCols - 1), photoH = photoW * 0.6;
  final photoBlock = hasPhoto ? photoH + lead * 2.8 : 0.0;
  if (hasPhoto) {
    final pcx = left + photoW / 2, pcy = cy + photoH / 2;
    final pm = b.mediaOf(p, 'photo') ?? b.mediaOf(p, 'media');
    if (pm != null) {
      cmds.addAll(_v4eCrop(b, 'photo', pm, pcx, pcy, photoW, photoH));
      if (b.flag('mono', true)) cmds.add(b.fx(b.id('photo'), 'mono', {'amount': 100}));
      cmds.add(b.fx(b.id('photo'), 'color', {'brightness': 0, 'contrast': 14, 'saturation': 0}));
    } else {
      cmds.add(b.shape('photo', 'rect', photoW, photoH, pcx, pcy, fill: '#8C877B', fill2: '#4E4B44'));
    }
    cmds.add(b.shape('photo_edge', 'rect', photoW, photoH, pcx, pcy, fill: 'none', stroke: '#47000000', strokeWidth: 1.5));
    final cap = b.str('caption', '');
    if (cap.isNotEmpty) {
      cmds.add({...b.text('cap', cap, photoW, lead * 1.6, pcx, cy + photoH + lead * 1.1, lead * 0.95, color: '#3A362E', weight: 500, align: 'left'), 'font': 'Playfair Display', 'italic': true});
    }
  }

  final quote = b.str('highlight', '');
  final qcol = b.c['highlight_column'] is num ? b.n('highlight_column', cols).round().clamp(1, cols).toInt() - 1 : cols - 1;
  final qfs = cw * 0.088;
  final qh = quote.isEmpty ? 0.0 : _v4eLines(quote, qfs, cw, 0.5) * qfs * 1.32;
  final greek = <List<double>>[];
  var qx = 0.0, qy = 0.0;
  for (int ci = 0; ci < cols; ci++) {
    final x0 = left + ci * (cw + gap);
    final colTop = cy + (hasPhoto && ci < photoCols ? photoBlock : 0.0);
    var top = colTop + lead * 0.5;
    if (ci > 0) thin.add([x0 - gap / 2, hasPhoto && ci < photoCols ? colTop : cy, x0 - gap / 2, bottom]);
    if (ci == qcol && quote.isNotEmpty) {
      final before = math.max(2, ((bottom - top) * 0.26 / lead).floor());
      greek.addAll(_v4eGreek(x0, top, cw, before, lead, seed + ci * 7));
      top += before * lead + lead * 0.5;
      qx = x0 + cw / 2;
      qy = top + qh / 2;
      top += qh + lead * 1.1;
    }
    final rows = ((bottom - top) / lead).floor();
    if (rows > 0) greek.addAll(_v4eGreek(x0, top, cw, rows, lead, seed + ci * 13 + 1));
  }
  if (hasPhoto && b.str('caption', '').isEmpty) {
    greek.add([left, cy + photoH + lead * 1.1, left + photoW * 0.7, cy + photoH + lead * 1.1]);
  }
  if (greek.isNotEmpty) cmds.add(_evRings(b, 'copy', greek, stroke: '#8F897B', width: lead * 0.36, name: 'Body copy'));
  cmds.add(_evRings(b, 'rules', heavy, stroke: ink, width: math.max(2.0, pw * 0.006), name: 'Rules'));
  cmds.add(_evRings(b, 'rules_thin', thin, stroke: '#6B665B', width: math.max(1.0, pw * 0.0018), name: 'Thin rules'));

  // The readable strip, highlighted, and the push onto it.
  final tH = b.start + math.max(0.95, b.c['highlight_at'] is num ? b.n('highlight_at', 2) : math.min(2.0, b.dur * 0.4));
  if (quote.isNotEmpty) {
    cmds.add({
      ...b.text('quote', quote, cw, qh, qx, qy, qfs, color: ink, weight: 700, align: 'left'),
      'font': 'Playfair Display',
      'marks': [
        {'phrase': quote, 'style': 'highlight', 'color': _evInk(b.str('highlight_color', '#FFE14D'), 0xCC), 'delay': tH - b.start + 0.25, 'duration': 0.9},
      ],
    });
  }
  cmds.add(b.path('fold_d', [[-pw / 2, ph * 0.03], [pw / 2, ph * 0.03]], stroke: '#26000000', width: 2));
  cmds.add(b.path('fold_l', [[-pw / 2, ph * 0.03 + 2.5], [pw / 2, ph * 0.03 + 2.5]], stroke: '#40FFFFFF', width: 2));

  final source = b.str('source', '');
  if (source.isNotEmpty) {
    final sfs = pw * 0.028;
    final sw = source.length * sfs * 0.58 + sfs * 1.6;
    final sx = -pw / 2 + sw / 2, sy = ph / 2 + sfs * 1.5;
    cmds.add(b.shape('src_tag', 'rect', sw, sfs * 1.8, sx, sy, fill: '#F2A6A6', corner: sfs * 0.3));
    cmds.add(b.fx(b.id('src_tag'), 'shadow', {'distance': 5, 'blur': 9, 'opacity': 45}));
    cmds.add({...b.text('src', source, sw, sfs * 1.8, sx, sy, sfs, color: '#5A1414', weight: 700), 'font': 'Playfair Display'});
  }

  cmds.addAll(_v4eRise(b, x, y, tilt, turn: 3.5));
  final z = b.n('zoom', quote.isEmpty ? 1.0 : 1.35);
  if (quote.isNotEmpty && z > 1.01) {
    cmds.addAll(_v4eZoomTo(b, x, y, qx, qy, z, tH - 0.3, 0.9, tilt: tilt));
  } else {
    cmds.addAll(_v4eDrift(b, 5));
  }
  final out = _evFinish(b, cmds, enter: 'none', exit: null);
  final t3 = b.c['tilt3d'];
  if (t3 != false) out.addAll(_v4eTilt3d(b, out, x, y, t3, 'Newspaper page (3D)'));
  return out;
}

// ------------------------------------------------------------ clipboard_doc

/// Clipboard lying on a desk (top-down); the lines on its page are highlighted
/// one by one.
List<Map<String, dynamic>> _v4eClipboard(_B b0, Project p) {
  final lines = b0.list('lines');
  final greekMode = lines.isEmpty;
  final n = greekMode ? b0.n('rows', 7).round().clamp(1, 14).toInt() : lines.length;
  final hlRaw = b0.c['highlights'];
  final hl = hlRaw is List ? {for (final v in hlRaw) if (v is num) v.toInt()} : {for (int i = 0; i < n; i++) i};
  final interval = math.max(0.15, b0.n('interval', 0.8));
  final b = _evWithDur(b0, 1.0 + hl.length * interval + 1.3);
  final pw = b.c['width'] is num ? _evSize(b, 'width', 0.32, b.w, limit: 1) : math.min(b.w * 0.34, b.h * 0.78 / 1.5);
  final ph = pw * 1.36;
  final bw = pw * 1.1, bh = ph * 1.1;
  final x = b.f('x', b.w * 0.5, b.w), y = b.f('y', b.h * 0.52, b.h);
  final tilt = b.n('tilt', -4);
  final seed = _evSeed(b.root);
  final cmds = <Map<String, dynamic>>[];

  // Desk.
  final desk = b.str('desk', 'wood');
  final dm = p.media[desk];
  if (dm != null && dm.type != MediaType.audio) {
    final s = math.max(b.w / math.max(1, dm.width), b.h / math.max(1, dm.height)) * 1.04;
    cmds.add({...b.media('bd', dm, b.w / 2, b.h / 2, widthPx: dm.width * s), 'name': 'Desk'}..remove('parent'));
    cmds.add(b.fx(b.id('bd'), 'vignette', {'amount': 60}));
  } else if (desk != 'none') {
    final wood = desk.startsWith('#') ? _evOpaque(desk) : '#5B3D25';
    cmds.add(b.backdrop('bd', wood, color2: _shade(wood, 0.5), name: 'Desk'));
    cmds.add(b.fx(b.id('bd'), 'grunge', {'amount': 45}));
    cmds.add(b.fx(b.id('bd'), 'vignette', {'amount': 70}));
    final rnd = math.Random(seed);
    final grain = <List<double>>[];
    for (int i = 0; i < 34; i++) {
      final gy = rnd.nextDouble() * b.h, gx = rnd.nextDouble() * b.w * 0.8 - b.w * 0.1, gl = b.w * (0.2 + rnd.nextDouble() * 0.6);
      grain.add([gx, gy, gx + gl * 0.5, gy + (rnd.nextDouble() - 0.5) * b.h * 0.006, gx + gl, gy + (rnd.nextDouble() - 0.5) * b.h * 0.004]);
    }
    cmds.add(_evRings(b, 'bd_grain', grain, stroke: '#1F000000', width: b.h * 0.003, name: 'Wood grain')..remove('parent'));
    final seams = <List<double>>[for (int i = 1; i <= 3; i++) [0, b.h * (i * 0.27 - 0.04), b.w, b.h * (i * 0.27 - 0.04)]];
    cmds.add(_evRings(b, 'bd_seams', seams, stroke: '#59000000', width: b.h * 0.004, name: 'Plank seams')..remove('parent'));
  }

  cmds.addAll(b.group('Clipboard', x: x, y: y, tilt: tilt));
  final board = b.id('board');
  cmds.add(b.shape('board', 'rect', bw, bh, 0, 0, fill: '#7A5A3A', fill2: '#57401F', corner: bw * 0.025));
  cmds.add(b.fx(board, 'grunge', {'amount': 25}));
  cmds.add(b.fx(board, 'shadow', {'distance': 28, 'blur': 40, 'opacity': 65}));
  final py0 = bh * 0.02;
  cmds.add(b.shape('page2', 'rect', pw, ph, pw * 0.012, py0 + ph * 0.006, fill: '#E4DECE'));
  cmds.add(b.setp(b.id('page2'), 'rotation', [0, 0, 0.9]));
  cmds.add(b.fx(b.id('page2'), 'shadow', {'distance': 4, 'blur': 8, 'opacity': 35}));
  final page = b.id('page');
  cmds.add(b.shape('page', 'rect', pw, ph, 0, py0, fill: '#F8F5EC', fill2: '#EDE8DA'));
  cmds.add(b.fx(page, 'paper', {'amount': 40}));
  cmds.add(b.fx(page, 'shadow', {'distance': 4, 'blur': 8, 'opacity': 35}));

  // Page content.
  final pad = pw * 0.1, tw = pw - pad * 2, leftX = -pw / 2 + pad;
  var ly = py0 - ph / 2 + pw * 0.19;
  final ref = b.str('ref', '');
  if (ref.isNotEmpty) {
    final rs = pw * 0.028;
    cmds.add({...b.text('ref', ref, tw, rs * 1.5, 0, ly - rs * 1.4, rs, color: '#6B665B', weight: 400, align: 'right'), 'font': 'Special Elite'});
  }
  final title = b.str('title', '');
  if (title.isNotEmpty) {
    final ts = pw * 0.056;
    final thh = _v4eLines(title, ts, tw, 0.62) * ts * 1.3;
    cmds.add({...b.text('title', title.toUpperCase(), tw, thh, 0, ly + thh / 2, ts, color: '#1E1C18', weight: 700, align: 'left'), 'font': 'Special Elite'});
    ly += thh + ts * 0.3;
    cmds.add(b.path('title_rule', [[leftX, ly], [leftX + tw, ly]], stroke: '#3A362E', width: math.max(1.5, pw * 0.004)));
    ly += ts * 0.7;
  }
  final fs = pw * 0.043, lh = fs * 1.9;
  final hc = _evInk(b.str('highlight_color', '#FFE14D'), 0xCC);
  final greek = <List<double>>[];
  var t = b.start + 1.0;
  for (int i = 0; i < n; i++) {
    final on = hl.contains(i);
    if (greekMode) {
      final segs = _v4eGreek(leftX, ly + lh / 2, tw, 1, lh, seed + i * 5);
      final lineEnd = segs.isEmpty ? leftX + tw * 0.5 : segs.last[2];
      if (on) cmds.addAll(_v4eSweep(b, 'hl$i', leftX - fs * 0.2, ly + lh / 2, lineEnd - leftX + fs * 0.4, lh * 0.62, hc, t, 0.45));
      greek.addAll(segs);
      ly += lh;
    } else {
      final text = lines[i];
      final thh = _v4eLines(text, fs, tw, 0.6) * fs * 1.5;
      cmds.add({
        ...b.text('line$i', text, tw, thh, 0, ly + thh / 2, fs, color: '#24211C', weight: 400, align: 'left'),
        'font': 'Special Elite',
        if (on) 'marks': [{'phrase': text, 'style': 'highlight', 'color': hc, 'delay': t - b.start, 'duration': 0.5}],
      });
      ly += thh + fs * 0.55;
    }
    if (on) t += interval;
  }
  if (greek.isNotEmpty) cmds.add(_evRings(b, 'copy', greek, stroke: '#77726A', width: fs * 0.42, name: 'Lines'));

  // Metal clip.
  final clipW = bw * 0.34, clipH = bw * 0.1;
  final cyc = -bh / 2 + clipH * 0.62;
  cmds.add(b.shape('clip_top', 'rect', clipW * 0.42, clipH * 0.7, 0, cyc - clipH * 0.6, fill: 'none', stroke: '#9A9DA3', strokeWidth: clipH * 0.16, corner: clipH * 0.3));
  cmds.add(b.shape('clip_base', 'rect', clipW, clipH, 0, cyc, fill: '#C9CCD1', fill2: '#74777E', corner: clipH * 0.18));
  cmds.add(b.fx(b.id('clip_base'), 'shadow', {'distance': 6, 'blur': 10, 'opacity': 55}));
  cmds.add(b.path('clip_hi', [[-clipW * 0.44, cyc - clipH * 0.24], [clipW * 0.44, cyc - clipH * 0.24]], stroke: '#A6FFFFFF', width: math.max(1.5, clipH * 0.07)));
  cmds.add(b.shape('rivet_l', 'ellipse', clipH * 0.2, clipH * 0.2, -clipW * 0.37, cyc + clipH * 0.12, fill: '#5C5F66'));
  cmds.add(b.shape('rivet_r', 'ellipse', clipH * 0.2, clipH * 0.2, clipW * 0.37, cyc + clipH * 0.12, fill: '#5C5F66'));

  // A pen lying beside the board.
  if (b.flag('pen', true)) {
    cmds.addAll(b.nul('pen', bw * 0.68, bh * 0.16, name: 'Pen'));
    final pn = b.id('pen');
    cmds.add(b.setp(pn, 'rotation', [0, 0, 74]));
    final pl = bh * 0.46, pt = bh * 0.024;
    cmds.add({...b.shape('pen_body', 'rect', pl, pt, 0, 0, fill: '#2A2C33', fill2: '#0B0C0F', corner: pt / 2), 'parent': pn});
    cmds.add(b.fx(b.id('pen_body'), 'shadow', {'distance': 10, 'blur': 14, 'opacity': 55}));
    cmds.add({...b.shape('pen_band', 'rect', pl * 0.035, pt * 1.04, pl * 0.22, 0, fill: '#C9B37A', fill2: '#8C7A4C'), 'parent': pn});
    cmds.add(_evPoly(b, 'pen_tip', [[pl / 2 - 1, -pt * 0.42], [pl / 2 + pt * 1.7, 0], [pl / 2 - 1, pt * 0.42]], '#B9BCC2', parent: pn));
  }

  cmds.addAll(_v4eRise(b, x, y, tilt, rise: b.h * 0.1, turn: -3, d: 0.6));
  cmds.addAll(_v4eDrift(b, 6));
  final out = _evFinish(b, cmds, enter: 'none', exit: null);
  final t3 = b.c['tilt3d'];
  if (t3 != null && t3 != false) out.addAll(_v4eTilt3d(b, out, x, y, t3, 'Clipboard (3D)'));
  return out;
}

// ----------------------------------------------------------------- web_card

/// Browser window (scrolls to the quote), social post card, or typed document
/// sheet; the quoted phrase is highlighted and the card pushes in on it.
List<Map<String, dynamic>> _v4eWebCard(_B b0, Project p) {
  final b = _evWithDur(b0, 6);
  final kind = b.str('kind', 'web');
  final dark = b.str('theme', 'light') == 'dark';
  final title = b.str('title', kind == 'tweet' ? 'Account Name' : 'Headline of the page');
  final source = b.str('source', kind == 'tweet' ? '@handle' : 'example.com');
  final body = b.str('body', 'Add the quoted passage from your source here.');
  final quote = b.str('highlight', '');
  final x = b.f('x', b.w * 0.5, b.w), y = b.f('y', b.h * 0.5, b.h);
  final tilt = b.n('tilt', kind == 'doc' ? -2.5 : -1.5);
  final pw = _evSize(b, 'width', kind == 'tweet' ? 0.44 : (kind == 'doc' ? 0.4 : 0.52), b.w, limit: 1);
  final paper = dark ? '#16181C' : (kind == 'doc' ? '#F6F3E9' : '#FFFFFF');
  final ink = dark ? '#ECECEC' : '#1C1C1E';
  final grey = dark ? '#8B9099' : '#6E737B';
  final faint = dark ? '#3A3E46' : '#C9CCD1';
  final media = b.mediaOf(p, 'media');
  final seed = _evSeed(b.root);
  final tH = b.start + math.max(1.0, b.c['highlight_at'] is num ? b.n('highlight_at', 2.2) : math.min(2.2, b.dur * 0.4));
  final marks = quote.isEmpty
      ? null
      : [
          {'phrase': quote, 'style': 'highlight', 'color': _evInk(b.str('highlight_color', dark ? '#E8F53A' : '#FFE14D'), dark ? 0x70 : 0xCC), 'delay': tH - b.start + 0.2, 'duration': 0.8},
        ];
  final cmds = <Map<String, dynamic>>[];
  final bd = b.str('backdrop', 'none');
  if (bd != 'none') cmds.addAll(_evBackdrop(b, bd));
  cmds.addAll(b.group(kind == 'tweet' ? 'Post Card' : (kind == 'doc' ? 'Document Card' : 'Web Card'), x: x, y: y, tilt: tilt));
  const hx = 0.0; // where the quote ends up (group coordinates)
  var hy = 0.0;

  if (kind == 'tweet') {
    final pad = pw * 0.06, iw = pw - pad * 2;
    final av = pw * 0.12;
    final bfs = pw * 0.046;
    final bh = _v4eLines(body, bfs, iw) * bfs * 1.42;
    final mh = media == null ? 0.0 : iw * 0.56;
    final meta = b.str('date', '');
    final ch = pad + av + pad * 0.6 + bh + (media == null ? 0.0 : pad * 0.6 + mh) + pad * 0.8 + bfs * 1.2 + pad * 0.8;
    cmds.add(b.shape('card', 'rect', pw, ch, 0, 0, fill: paper, stroke: dark ? '#2A2D33' : '#E3E5E8', strokeWidth: 1.5, corner: pw * 0.03));
    cmds.add(b.fx(b.id('card'), 'shadow', {'distance': 18, 'blur': 30, 'opacity': 50}));
    var cy = -ch / 2 + pad;
    final ax = -pw / 2 + pad + av / 2;
    final am = b.mediaOf(p, 'avatar');
    if (am != null) {
      cmds.addAll(_v4eCrop(b, 'avatar', am, ax, cy + av / 2, av, av, shape: 'ellipse', feather: 1));
    } else {
      cmds.add(b.shape('avatar', 'ellipse', av, av, ax, cy + av / 2, fill: '#9AA0A8', fill2: '#6C727A'));
      final ini = title.trim().isEmpty ? '' : title.trim().substring(0, 1).toUpperCase();
      cmds.add({...b.text('avatar_ini', ini, av, av * 0.6, ax, cy + av / 2, av * 0.44, color: '#FFFFFF', weight: 800), 'font': 'Inter'});
    }
    final nx = -pw / 2 + pad + av + pad * 0.5, nw = iw - av - pad * 0.5;
    cmds.add({...b.text('title', title, nw, pw * 0.056, nx + nw / 2, cy + av * 0.3, pw * 0.04, color: ink, weight: 800, align: 'left'), 'font': 'Inter'});
    cmds.add({...b.text('source', source, nw, pw * 0.046, nx + nw / 2, cy + av * 0.74, pw * 0.032, color: grey, weight: 500, align: 'left'), 'font': 'Inter'});
    cy += av + pad * 0.6;
    cmds.add({
      ...b.text('body', body, iw, bh, 0, cy + bh / 2, bfs, color: ink, weight: 500, align: 'left'),
      'font': 'Inter',
      if (marks != null) 'marks': marks,
    });
    hy = cy + bh / 2;
    cy += bh;
    if (media != null) {
      cy += pad * 0.6;
      cmds.addAll(_v4eCrop(b, 'media', media, 0, cy + mh / 2, iw, mh));
      cmds.add(b.shape('media_edge', 'rect', iw, mh, 0, cy + mh / 2, fill: 'none', stroke: dark ? '#2A2D33' : '#D9DCE0', strokeWidth: 1.5));
      cy += mh;
    }
    cy += pad * 0.8;
    cmds.add(b.path('rule', [[-iw / 2, cy - pad * 0.35], [iw / 2, cy - pad * 0.35]], stroke: faint, width: 1.5));
    if (meta.isNotEmpty) {
      cmds.add({...b.text('date', meta, iw, bfs * 1.2, 0, cy + bfs * 0.5, pw * 0.03, color: grey, weight: 500, align: 'left'), 'font': 'Inter'});
    } else {
      cmds.add(_evRings(b, 'meta', [
        [-iw / 2, cy + bfs * 0.5, -iw / 2 + iw * 0.16, cy + bfs * 0.5],
        [-iw / 2 + iw * 0.2, cy + bfs * 0.5, -iw / 2 + iw * 0.3, cy + bfs * 0.5],
        [-iw / 2 + iw * 0.36, cy + bfs * 0.5, -iw / 2 + iw * 0.5, cy + bfs * 0.5],
      ], stroke: faint, width: bfs * 0.34, name: 'Meta line'));
    }
  } else if (kind == 'doc') {
    final ph = math.min(pw * 1.3, b.h * 0.86);
    final pad = pw * 0.1, iw = pw - pad * 2, left = -pw / 2 + pad;
    final sheet = b.id('sheet');
    cmds.add(b.shape('sheet', 'rect', pw, ph, 0, 0, fill: paper, fill2: dark ? '#0E0F12' : '#ECE7D8'));
    cmds.add(b.fx(sheet, dark ? 'grunge' : 'paper', {'amount': dark ? 20 : 45}));
    cmds.add(b.fx(sheet, 'shadow', {'distance': 20, 'blur': 30, 'opacity': 55}));
    cmds.add(b.shape('hole_a', 'ellipse', pw * 0.028, pw * 0.028, -pw / 2 + pad * 0.42, -ph * 0.22, fill: '#59000000'));
    cmds.add(b.shape('hole_b', 'ellipse', pw * 0.028, pw * 0.028, -pw / 2 + pad * 0.42, ph * 0.22, fill: '#59000000'));
    var cy = -ph / 2 + pad;
    final rs = pw * 0.027;
    cmds.add({...b.text('source', source, iw, rs * 1.5, 0, cy - rs * 0.4, rs, color: grey, weight: 400, align: 'right'), 'font': 'Special Elite'});
    cy += rs * 1.6;
    final ts = pw * 0.05;
    final thh = _v4eLines(title, ts, iw, 0.62) * ts * 1.3;
    cmds.add({...b.text('title', title.toUpperCase(), iw, thh, 0, cy + thh / 2, ts, color: ink, weight: 700, align: 'left'), 'font': 'Special Elite'});
    cy += thh + ts * 0.35;
    cmds.add(b.path('rule', [[left, cy], [left + iw, cy]], stroke: ink, width: math.max(1.5, pw * 0.004)));
    cy += ts * 0.8;
    final bfs = pw * 0.036, lead = bfs * 1.55;
    final greek = <List<double>>[..._v4eGreek(left, cy + lead / 2, iw, 3, lead, seed)];
    cy += lead * 3.6;
    final bh = _v4eLines(body, bfs, iw, 0.6) * bfs * 1.5;
    cmds.add({
      ...b.text('body', body, iw, bh, 0, cy + bh / 2, bfs, color: ink, weight: 400, align: 'left'),
      'font': 'Special Elite',
      if (marks != null) 'marks': marks,
    });
    hy = cy + bh / 2;
    cy += bh + lead * 0.8;
    final rows = ((ph / 2 - pad - cy) / lead).floor();
    if (rows > 0) greek.addAll(_v4eGreek(left, cy + lead / 2, iw, rows, lead, seed + 3));
    cmds.add(_evRings(b, 'copy', greek, stroke: dark ? '#4A4E57' : '#8D887C', width: bfs * 0.4, name: 'Typed lines'));
    if (media != null) {
      // A photo paper-clipped to the top-right corner.
      final mw = pw * 0.26, mhh = pw * 0.3;
      final mx = pw / 2 - mw * 0.45, my = -ph / 2 + mhh * 0.5;
      cmds.addAll(b.nul('clipped', mx, my, name: 'Clipped photo'));
      final cn = b.id('clipped');
      cmds.add(b.setp(cn, 'rotation', [0, 0, 4]));
      cmds.add({...b.shape('media_frame', 'rect', mw * 1.1, mhh * 1.1, 0, 0, fill: '#F7F4EC'), 'parent': cn});
      cmds.add(b.fx(b.id('media_frame'), 'shadow', {'distance': 8, 'blur': 14, 'opacity': 50}));
      cmds.addAll(_v4eCrop(b, 'media', media, 0, 0, mw, mhh, parent: cn));
      cmds.add({...b.shape('paperclip', 'rect', mw * 0.09, mhh * 0.34, -mw * 0.3, -mhh * 0.52, fill: 'none', stroke: '#9A9DA3', strokeWidth: 3, corner: mw * 0.045), 'parent': cn});
    }
  } else {
    // Browser window: chrome bar, address pill, a page that scrolls to the quote.
    final ph = math.min(pw * 0.78, b.h * 0.8);
    final bar = ph * 0.085;
    final pad = pw * 0.06, iw = pw - pad * 2, left = -pw / 2 + pad;
    final vh = ph - bar, viewTop = -ph / 2 + bar;
    cmds.add(b.shape('window', 'rect', pw, ph, 0, 0, fill: paper, corner: pw * 0.014));
    cmds.add(b.fx(b.id('window'), 'shadow', {'distance': 22, 'blur': 36, 'opacity': 55}));
    final view = b.id('view');
    cmds.add({...b.shape('view', 'rect', pw, vh, 0, bar / 2, fill: '#FFFFFF'), 'name': 'Viewport matte'});
    cmds.addAll(b.nul('scroll', 0, 0, name: 'Page scroll'));
    final sc = b.id('scroll');
    final content = <String>[];
    void put(Map<String, dynamic> c) {
      cmds.add({...c, 'parent': sc});
      content.add('${c['id']}');
    }

    var cy = viewTop + pad * 0.8;
    final ks = pw * 0.022;
    put({...b.text('source', source.toUpperCase(), iw, ks * 1.5, 0, cy + ks * 0.7, ks, color: '#C62828', weight: 800, align: 'left'), 'font': 'Inter', 'letter_spacing': ks * 0.12});
    cy += ks * 2.1;
    final ts = pw * 0.05;
    final thh = _v4eLines(title, ts, iw, 0.5) * ts * 1.18;
    put({...b.text('title', title, iw, thh, 0, cy + thh / 2, ts, color: ink, weight: 800, align: 'left'), 'font': 'Playfair Display'});
    cy += thh + ts * 0.4;
    final bfs = pw * 0.03, lead = bfs * 1.55;
    final greek = <List<double>>[[left, cy, left + iw * 0.28, cy]];
    cy += lead;
    if (media != null) {
      final mh = iw * 0.46;
      for (final c in _v4eCrop(b, 'media', media, 0, cy + mh / 2, iw, mh, parent: sc)) {
        cmds.add(c);
      }
      content.add(b.id('media'));
      cy += mh + lead * 0.8;
    }
    greek.addAll(_v4eGreek(left, cy + lead / 2, iw, 3, lead, seed));
    cy += lead * 3.5;
    final bh = _v4eLines(body, bfs, iw) * bfs * 1.5;
    put({
      ...b.text('body', body, iw, bh, 0, cy + bh / 2, bfs, color: ink, weight: 400, align: 'left'),
      'font': 'Inter',
      if (marks != null) 'marks': marks,
    });
    final quoteY = cy + bh / 2;
    cy += bh + lead * 0.7;
    final more = math.max(6, ((viewTop + vh * 1.7 - cy) / lead).ceil());
    greek.addAll(_v4eGreek(left, cy + lead / 2, iw, more, lead, seed + 5));
    cy += more * lead;
    put(_evRings(b, 'copy', greek, stroke: faint, width: bfs * 0.42, name: 'Page copy'));
    for (final id in content) {
      cmds.add({'op': 'update_layer', 'layer': id, 'matte': {'layer': view, 'mode': 'alpha'}});
    }
    final maxScroll = math.max(0.0, cy - (viewTop + vh));
    final scrollPx = b.c['scroll'] == false ? 0.0 : (quoteY - (viewTop + vh * 0.42)).clamp(0.0, maxScroll).toDouble();
    hy = quoteY - scrollPx;

    // Chrome on top of the page.
    final barY = -ph / 2 + bar / 2;
    final chrome = dark ? '#22252B' : '#ECEDEF';
    cmds.add(b.shape('bar', 'rect', pw, bar, 0, barY, fill: chrome, corner: pw * 0.014));
    cmds.add(b.shape('bar_low', 'rect', pw, bar * 0.5, 0, barY + bar * 0.25, fill: chrome));
    for (int i = 0; i < 3; i++) {
      cmds.add(b.shape('dot$i', 'ellipse', bar * 0.26, bar * 0.26, -pw / 2 + bar * 0.62 + i * bar * 0.44, barY, fill: dark ? '#4A4E57' : '#C2C5CA'));
    }
    cmds.add(b.shape('address', 'rect', pw * 0.5, bar * 0.58, 0, barY, fill: dark ? '#111317' : '#FFFFFF', corner: bar * 0.29));
    cmds.add({...b.text('url', source, pw * 0.48, bar * 0.58, 0, barY, bar * 0.3, color: grey, weight: 500), 'font': 'Inter'});
    final thumb = b.id('thumb');
    final thx = pw / 2 - pw * 0.012;
    cmds.add(b.shape('thumb', 'rect', pw * 0.007, vh * 0.2, thx, viewTop + vh * 0.13, fill: dark ? '#59FFFFFF' : '#47000000', corner: pw * 0.0035));
    if (scrollPx > 1) {
      final t0 = b.start + 0.6, t1 = math.max(t0 + 0.3, tH - 0.25);
      cmds.add(_evKf(sc, 'position', t0, [0, 0, 0], _evInOut));
      cmds.add(_evKf(sc, 'position', t1, [0, -scrollPx, 0]));
      cmds.add(_evKf(thumb, 'position', t0, [thx, viewTop + vh * 0.13, 0], _evInOut));
      cmds.add(_evKf(thumb, 'position', t1, [thx, viewTop + vh * (0.13 + 0.6 * scrollPx / math.max(1.0, maxScroll)), 0]));
    }
  }

  cmds.addAll(_v4eRise(b, x, y, tilt, rise: b.h * 0.16, turn: 2.5, d: 0.5));
  final z = b.n('zoom', quote.isEmpty ? 1.0 : (kind == 'tweet' ? 1.25 : 1.4));
  if (z > 1.01) {
    cmds.addAll(_v4eZoomTo(b, x, y, hx, hy, z, tH - 0.15, 0.8, tilt: tilt));
  } else {
    cmds.addAll(_v4eDrift(b, 5));
  }
  final out = _evFinish(b, cmds, enter: 'none', exit: null);
  final t3 = b.c['tilt3d'];
  if (t3 != null && t3 != false) out.addAll(_v4eTilt3d(b, out, x, y, t3, 'Web card (3D)'));
  return out;
}

// ----------------------------------------------------------- cross_out_grid

/// Grid of labelled paper tiles; the listed ones are crossed out one by one
/// with two brush strokes and fall back, the kept ones lift.
List<Map<String, dynamic>> _v4eCrossGrid(_B b0, Project p) {
  var items = b0.specs('items', 'text');
  if (items.isEmpty) items = [for (int i = 1; i <= 6; i++) {'text': 'ITEM $i'}];
  final n = items.length;
  final first = b0.n('first', 1.0), interval = math.max(0.15, b0.n('interval', 0.55));
  final keepRaw = b0.c['keep'];
  final keep = keepRaw is List ? {for (final v in keepRaw) if (v is num) v.toInt()} : <int>{};
  final crossRaw = b0.c['cross'];
  final cross = crossRaw is List
      ? [for (final v in crossRaw) if (v is num && v >= 0 && v < n) v.toInt()]
      : [for (int i = 0; i < n; i++) if (!keep.contains(i)) i];
  final b = _evWithDur(b0, first + cross.length * interval + 1.4);
  final cols = b.c['columns'] is num ? b.n('columns', 3).round().clamp(1, 8).toInt() : math.min(n, math.max(2, math.sqrt(n * 1.7).ceil()));
  final rows = (n / cols).ceil();
  final gw = _evSize(b, 'width', 0.78, b.w, limit: 1);
  final gap = gw * 0.03;
  final anyMedia = items.any((it) => it['media'] != null && p.media['${it['media']}'] != null);
  var tw = (gw - gap * (cols - 1)) / cols;
  var th = tw * (anyMedia ? 1.0 : 0.62);
  final fitH = b.h * 0.8 / (rows * th + (rows - 1) * gap);
  if (fitH < 1) {
    tw *= fitH;
    th *= fitH;
  }
  final gridH = rows * th + (rows - 1) * gap;
  final x = b.f('x', b.w / 2, b.w), y = b.f('y', b.h / 2, b.h);
  final color = b.str('color', '#C3141B');
  final fs = b.c['size'] is num ? b.f('size', b.h * 0.03, b.h) : th * (anyMedia ? 0.12 : 0.2);
  final rnd = math.Random(_evSeed(b.root));
  final cmds = b.group('Cross-out Grid', x: x, y: y);
  cmds.addAll(_v4eDrift(b, 4));

  final centres = <List<double>>[];
  final partsOf = <List<String>>[];
  for (int i = 0; i < n; i++) {
    final it = items[i];
    final r = i ~/ cols, ci = i % cols;
    final cnt = r == rows - 1 ? n - r * cols : cols;
    final rowW = cnt * tw + (cnt - 1) * gap;
    final cx = -rowW / 2 + tw / 2 + ci * (tw + gap), cy = -gridH / 2 + th / 2 + r * (th + gap);
    final tiltI = (rnd.nextDouble() * 2 - 1) * 2.2;
    centres.add([cx, cy]);
    final tIn = b.start + math.min(i * 0.07, b.dur * 0.3);
    final du = math.max(0.1, b.end - tIn);
    cmds.addAll(b.nul('t$i', cx, cy, st: tIn, du: du, name: 'Tile ${i + 1}'));
    final tn = b.id('t$i');
    cmds.add(b.setp(tn, 'rotation', [0, 0, tiltI]));
    Map<String, dynamic> inTile(Map<String, dynamic> c) => {...c, 'parent': tn, 'start': tIn, 'duration': du};
    final card = b.id('t${i}_card');
    cmds.add(inTile(b.shape('t${i}_card', 'rect', tw, th, 0, 0, fill: '#F4F0E5', fill2: '#E6E0D1', corner: tw * 0.015)));
    cmds.add(b.fx(card, 'paper', {'amount': 35}));
    cmds.add(b.fx(card, 'shadow', {'distance': 10, 'blur': 16, 'opacity': 50}));
    final parts = <String>[card];
    final m = it['media'] == null ? null : p.media['${it['media']}'];
    var labelY = 0.0;
    if (m != null && m.type != MediaType.audio) {
      final edge = tw * 0.06, ih = th * 0.7;
      for (final c in _v4eCrop(b, 't${i}_img', m, 0, -th / 2 + edge + ih / 2, tw - edge * 2, ih)) {
        cmds.add(c['op'] == 'add_layer' ? inTile(c) : c);
      }
      parts.add(b.id('t${i}_img'));
      labelY = th / 2 - (th - ih - edge) / 2;
    }
    final label = '${it['text'] ?? ''}';
    if (label.isNotEmpty) {
      cmds.add(inTile({...b.text('t${i}_label', label.toUpperCase(), tw * 0.9, fs * 2.6, 0, labelY, fs, color: '#1B1B1D', weight: 800), 'font': 'Poppins'}));
      parts.add(b.id('t${i}_label'));
    }
    partsOf.add(parts);
    cmds.add({'op': 'animate_in', 'layer': tn, 'preset': 'pop', 'duration': 0.35});
  }

  // Brush crosses, one tile at a time.
  final dim = b.n('dim', 45).clamp(0, 100).toDouble();
  final sw = math.min(tw, th) * 0.085;
  final a = tw * 0.36, bb = th * 0.36;
  var t = b.start + first;
  for (final i in cross) {
    final cx = centres[i][0], cy = centres[i][1];
    for (int s = 0; s < 2; s++) {
      final dirx = s == 0 ? 1.0 : -1.0;
      final pts = <List<double>>[];
      for (int k = 0; k <= 6; k++) {
        final u = k / 6;
        final bow = math.sin(u * math.pi) * sw * 0.8;
        final wob = (rnd.nextDouble() - 0.5) * sw * 0.7 * math.sin(u * math.pi);
        pts.add([cx + dirx * (-a + 2 * a * u) + bow * 0.4, cy - bb + 2 * bb * u + wob - dirx * bow * 0.3]);
      }
      final ts = t + s * 0.16;
      final du = math.max(0.1, b.end - ts);
      // The stroke, a darker loaded edge and a dry streak (three passes read as bristles).
      final passes = [
        ('x${i}_$s', color, sw, 0.0),
        ('x${i}_${s}_edge', _shade(_evOpaque(color), 0.7), sw * 0.2, sw * 0.3),
        ('x${i}_${s}_dry', '#33FFFFFF', sw * 0.1, -sw * 0.22),
      ];
      for (final (part, stroke, width, shift) in passes) {
        cmds.add({
          ...b.path(part, [for (final q in pts) [q[0] + shift * dirx, q[1] - shift]], stroke: stroke, width: width, smooth: true, st: ts, du: du),
          'name': 'Cross ${i + 1}',
        });
        cmds.add(_evKf(b.id(part), 'trim', ts, [0, 0], _evPen));
        cmds.add(_evKf(b.id(part), 'trim', ts + 0.2, [0, 100]));
      }
    }
    if (dim < 100) {
      for (final id in partsOf[i]) {
        cmds.add(_evKf(id, 'opacity', t + 0.3, 100, 'ease_out'));
        cmds.add(_evKf(id, 'opacity', t + 0.75, dim));
      }
    }
    t += interval;
  }
  // What is left lifts a little.
  for (final i in keep) {
    if (i < 0 || i >= n || cross.contains(i)) continue;
    final tn = b.id('t$i');
    cmds.add(_evKf(tn, 'scale', t, [100, 100, 100], _evBack));
    cmds.add(_evKf(tn, 'scale', t + 0.4, [110, 110, 100]));
  }
  return _evFinish(b, cmds, enter: 'none', exit: null);
}

// ----------------------------------------------------------- question_marks

/// Heavy ? / ! marks popping up around a subject and floating there.
List<Map<String, dynamic>> _v4eQuestionMarks(_B b0, Project p) {
  final b = _evWithDur(b0, 4);
  final n = b.n('count', 6).round().clamp(1, 16).toInt();
  var cx = b.f('x', b.w / 2, b.w), cy = b.f('y', b.h * 0.45, b.h);
  var rx = _evSize(b, 'radius', 0.3, b.h), ry = rx * 0.8;
  final sub = b.c['subject'] ?? b.c['attach'];
  if (sub is String) {
    final box = _evScreenBox(p.editComp, sub, b.start);
    if (box != null) {
      cx = (box[0] + box[2]) / 2;
      cy = box[1] + (box[3] - box[1]) * 0.35;
      if (b.c['radius'] == null) {
        rx = (box[2] - box[0]) * 0.5 + b.h * 0.08;
        ry = (box[3] - box[1]) * 0.32 + b.h * 0.06;
      }
    }
  }
  final symbol = b.str('symbol', '?');
  final symbols = b.list('symbols');
  final base = b.f('size', b.h * 0.11, b.h);
  final color = b.str('color', '#FFD21F');
  final flat = b.str('style', '3d') == 'flat';
  final rnd = math.Random(_evSeed(b.root));
  final cmds = b.group('Question Marks', x: 0, y: 0);
  for (int i = 0; i < n; i++) {
    final sym = symbols.isNotEmpty ? symbols[i % symbols.length] : (symbol == 'mix' ? (i % 3 == 2 ? '!' : '?') : symbol);
    // Spread over the arc above and beside the subject (not under it).
    final ang = (-205 + 230 * (i + 0.5) / n + (rnd.nextDouble() - 0.5) * 16) * math.pi / 180;
    final rad = 0.88 + rnd.nextDouble() * 0.3;
    final px = cx + math.cos(ang) * rx * rad, py = cy + math.sin(ang) * ry * rad;
    final depth = 0.62 + rnd.nextDouble() * 0.6;
    final fs = base * depth;
    final far = depth < 0.86;
    final rot0 = (rnd.nextDouble() - 0.5) * 34;
    final tIn = b.start + math.min(0.15 + i * 0.12, b.dur * 0.5);
    final du = math.max(0.1, b.end - tIn);
    cmds.addAll(b.nul('q$i', px, py, st: tIn, du: du, name: 'Mark ${i + 1}'));
    final qn = b.id('q$i');
    final glyph = b.id('q${i}_glyph');
    final tone = far ? _shade(_evOpaque(color), 0.8) : color;
    cmds.add({
      ...b.text('q${i}_glyph', sym, fs * 1.4, fs * 1.5, 0, 0, fs, color: tone, weight: 900),
      'parent': qn, 'start': tIn, 'duration': du, 'font': 'Anton',
      if (!flat) 'extrude': {'depth': fs * 0.13, 'color': _shade(_evOpaque(color), 0.45)},
    });
    cmds.add(b.fx(glyph, 'shadow', {'distance': fs * 0.1, 'blur': 16, 'opacity': 45}));
    if (far) cmds.add(b.fx(glyph, 'blur', {'amount': 4}));
    cmds.add(_evKf(qn, 'scale', tIn, [6, 6, 100], _evBack));
    cmds.add(_evKf(qn, 'scale', tIn + 0.38, [100, 100, 100], 'linear'));
    // Float: slow bob and wobble until it leaves.
    final tOut = math.max(tIn + 0.5, b.end - 0.3);
    final period = 1.0 + rnd.nextDouble() * 0.6;
    var tt = tIn, k = 0;
    while (tt < tOut && k < 10) {
      final up = k.isEven ? -1.0 : 1.0;
      cmds.add(_evKf(qn, 'position', tt, [px + up * fs * 0.04, py + up * fs * 0.09, 0], 'easy_ease'));
      cmds.add(_evKf(qn, 'rotation', tt, [0, 0, rot0 + up * 5], 'easy_ease'));
      tt += period;
      k++;
    }
    cmds.add(_evKf(qn, 'scale', tOut, [100, 100, 100], _evExpoIn));
    cmds.add(_evKf(qn, 'scale', b.end - 0.02, [4, 4, 100]));
  }
  return _evFinish(b, cmds, enter: 'none', exit: null);
}
// <<< v4-evid
