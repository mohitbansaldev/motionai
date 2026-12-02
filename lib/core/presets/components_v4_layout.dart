part of 'components.dart';

// v4-layout >>> MULTI-ITEM 3D LAYOUTS (docs/v4/layout_manual.md): ring carousel,
// CRT TV wall, angled panel collage, fan-out pile, versus split, photo ring
// orbit and the big canvas (a board in a precomp with a travelling 3D camera).
//
// Every item list follows one convention: `items: [media id | {media, label,
// ...}]` (or `media: [ids]` + `labels: [...]`). Without media a neutral
// placeholder is drawn, so every layout can be blocked out before the photos
// exist.

const _layoutTypes = [
  'ring_carousel', 'tv_wall', 'panel_collage', 'fan_out', 'versus_split', 'photo_ring_orbit', 'big_canvas',
];

const _layoutLabels = {
  'ring_carousel': 'Ring Carousel (3D)',
  'tv_wall': 'CRT TV Wall',
  'panel_collage': 'Angled Panel Collage',
  'fan_out': 'Fan-out Pile',
  'versus_split': 'Versus Split',
  'photo_ring_orbit': 'Photo Ring Orbit',
  'big_canvas': 'Big Canvas (camera board)',
};

List<Map<String, dynamic>>? _layoutBuild(Project p, Map<String, dynamic> c, _B b) {
  switch ('${c['type']}') {
    case 'ring_carousel':
      return _ringCarousel(b, p);
    case 'tv_wall':
      return _tvWall(b, p);
    case 'panel_collage':
      return _panelCollage(b, p);
    case 'fan_out':
      return _fanOut(b, p);
    case 'versus_split':
      return _versusSplit(b, p);
    case 'photo_ring_orbit':
      return _photoRingOrbit(b, p);
    case 'big_canvas':
      return _bigCanvas(b, p);
  }
  return null;
}

// ------------------------------------------------------------- helpers

const Map<String, dynamic> _lyExpoOut = {'type': 'bezier', 'x1': 0.16, 'y1': 1.0, 'x2': 0.3, 'y2': 1.0};
const Map<String, dynamic> _lyInOut = {'type': 'bezier', 'x1': 0.65, 'y1': 0.0, 'x2': 0.35, 'y2': 1.0};

/// Keyframe with a named ease or a bezier map.
Map<String, dynamic> _lyKf(String id, String prop, double t, dynamic v, [dynamic ease = 'easy_ease']) =>
    {'op': 'set_keyframe', 'target': id, 'prop': prop, 'time': t, 'value': v, 'ease': ease};

/// [b] with a default duration (when the command gave none).
_B _lyWithDur(_B b, double d) =>
    b.c['duration'] is num ? b : _B(b.w, b.h, {...b.c, 'duration': math.max(0.5, d)}, b.now, b.root);

/// One entry of an `items` list.
class _LyItem {
  final MediaAsset? media;
  final String label;
  final Map<String, dynamic> spec;
  const _LyItem(this.media, this.label, this.spec);
}

/// `items: [media id | {media, label, ...}]`, or `media` / `photos`: [ids]
/// with `labels`: [...]. Empty → [fallback] placeholders.
List<_LyItem> _lyItems(_B b, Project p, {required int fallback, int max = 12}) {
  final out = <_LyItem>[];
  final labels = b.list('labels');
  var specs = b.specs('items', 'media');
  if (specs.isEmpty) {
    final v = b.c['media'] ?? b.c['photos'];
    final ids = v is List ? [for (final e in v) '$e'] : (v is String ? [v] : const <String>[]);
    specs = [
      for (final id in ids) <String, dynamic>{'media': id},
    ];
  }
  for (int i = 0; i < specs.length && out.length < max; i++) {
    final s = specs[i];
    final mv = s['media'];
    final m = mv is String ? p.media[mv] : null;
    final label = '${s['label'] ?? (i < labels.length ? labels[i] : '')}';
    out.add(_LyItem(m != null && m.type != MediaType.audio ? m : null, label, s));
  }
  if (out.isEmpty) {
    for (int i = 0; i < fallback; i++) {
      out.add(const _LyItem(null, '', <String, dynamic>{}));
    }
  }
  return out;
}

/// A 3D null (anchor 0,0,0) at [pos]; child of [parent] (default: the group),
/// or of nothing with [root].
List<Map<String, dynamic>> _lyNul3(_B b, String part, List<double> pos, {String? parent, String? name, bool root = false}) => [
      {
        'op': 'add_layer', 'type': 'null', 'id': b.id(part), 'name': name ?? part, 'is3d': true,
        if (!root) 'parent': parent ?? b.g,
        'start': b.start, 'duration': b.dur, 'position': pos,
      },
      {'op': 'set_property', 'target': b.id(part), 'prop': 'anchor', 'value': [0, 0, 0]},
    ];

/// A transparent 2D layer: splits the 3D depth sort, so every 3D layer added
/// before it is always drawn behind every 3D layer added after it.
Map<String, dynamic> _lySep(_B b, String part) => {
      'op': 'add_layer', 'type': 'solid', 'id': b.id(part), 'name': 'Depth separator', 'color': '#00000000',
      'width': 2, 'height': 2, 'position': [0, 0, 0], 'start': b.start, 'duration': b.dur,
    };

/// Scale factor (1 = 100 %) that covers a [bw]×[bh] box with [m].
double _lyCover(MediaAsset m, double bw, double bh) => math.max(bw / math.max(1.0, m.width), bh / math.max(1.0, m.height));

/// Photo / video cover-fitted into a [bw]×[bh] box centred on x, y (a mask
/// crops the overflow); a gradient placeholder when [m] is null.
List<Map<String, dynamic>> _lyPhoto(_B b, String part, MediaAsset? m, double x, double y, double bw, double bh,
    {required String parent, bool is3d = false, double z = 0, String ph1 = '#7A746A', String ph2 = '#2F2C28', bool ellipse = false}) {
  final pos = [x, y, is3d ? z : 0.0];
  if (m == null) {
    return [
      {...b.shape(part, ellipse ? 'ellipse' : 'rect', bw, bh, x, y, fill: ph1, fill2: ph2), 'parent': parent, if (is3d) 'is3d': true, 'position': pos},
    ];
  }
  final k = _lyCover(m, bw, bh);
  return [
    {...b.media(part, m, x, y, widthPx: m.width * k, parent: parent), if (is3d) 'is3d': true, 'position': pos},
    {
      'op': 'add_mask', 'layer': b.id(part), 'shape': ellipse ? 'ellipse' : 'rect',
      'center': [m.width / 2, m.height / 2], 'size': [bw / k, bh / k], 'feather': 0,
    },
  ];
}

/// Outer size [w, h] of a [_lyCard] around a [pw]×[ph] photo.
List<double> _lyCardSize(_LyItem it, double pw, double ph) {
  final border = pw * 0.035;
  return [pw + border * 2, ph + border * 2 + (it.label.isEmpty ? 0.0 : pw * 0.17)];
}

/// A photographed print: paper frame with a soft shadow, the photo and (with
/// a label) a caption chip on the paper under it. Parts `<pre>_frame`,
/// `<pre>_photo`, `<pre>_chip`, `<pre>_label`, centred on [parent]. In 3D the
/// parts sit 0.6 px apart in z so the depth sort keeps their order.
List<Map<String, dynamic>> _lyCard(_B b, String pre, _LyItem it, double pw, double ph,
    {required String parent, bool is3d = false, String paper = '#F3EFE6', String accent = '#C62828'}) {
  final border = pw * 0.035;
  final capH = it.label.isEmpty ? 0.0 : pw * 0.17;
  final size = _lyCardSize(it, pw, ph);
  final fw = size[0], fh = size[1];
  Map<String, dynamic> put(Map<String, dynamic> m, double x, double y, double z) =>
      {...m, 'parent': parent, if (is3d) 'is3d': true, 'position': [x, y, is3d ? z : 0.0]};
  final cmds = <Map<String, dynamic>>[
    put(b.shape('${pre}_frame', 'rect', fw, fh, 0, 0, fill: paper, corner: pw * 0.012), 0, 0, 0),
    b.fx(b.id('${pre}_frame'), 'shadow', {'distance': 14, 'angle': 120, 'blur': 20, 'opacity': 58}),
    ..._lyPhoto(b, '${pre}_photo', it.media, 0, -fh / 2 + border + ph / 2, pw, ph, parent: parent, is3d: is3d, z: -0.6),
  ];
  if (it.label.isNotEmpty) {
    final cy = fh / 2 - (border + capH) / 2;
    final fs = math.min(capH * 0.4, pw * 0.86 / (math.max(1, it.label.length) * 0.62));
    cmds.add(put(b.shape('${pre}_chip', 'rect', pw, capH * 0.74, 0, cy, fill: accent, corner: capH * 0.14), 0, cy, -1.2));
    cmds.add(put(b.text('${pre}_label', it.label.toUpperCase(), pw * 0.94, capH * 0.74, 0, cy, fs, color: '#FFFFFF', weight: 800), 0, cy, -1.8));
  }
  return cmds;
}

/// Duotone pair [dark, light] of a named tint or "#RRGGBB".
List<String>? _lyTintPair(String t) => switch (t) {
      'red' => const ['#170303', '#FF5346'],
      'green' => const ['#03150B', '#63E08F'],
      'blue' => const ['#020B1A', '#5AA9FF'],
      'gold' => const ['#150E02', '#FFC857'],
      'teal' => const ['#02141A', '#4FD6D0'],
      _ => t.startsWith('#') ? [_shade(t, 0.09), t] : null,
    };

/// Effects that tint a photo: red | green | blue | gold | teal | mono | none | "#RRGGBB".
List<Map<String, dynamic>> _lyTint(_B b, String layerId, String tint, double amount) {
  if (tint == 'none' || tint.isEmpty) return <Map<String, dynamic>>[];
  if (tint == 'mono') {
    return [
      b.fx(layerId, 'mono', {'amount': 100}),
      b.fx(layerId, 'color', {'contrast': 14, 'brightness': -4}),
    ];
  }
  final pair = _lyTintPair(tint);
  if (pair == null) throw ArgumentError('Unknown tint "$tint". Use red, green, blue, gold, teal, mono, none or "#RRGGBB"');
  return [
    b.fx(layerId, 'duotone', {'dark': pair[0], 'light': pair[1], 'amount': amount}),
  ];
}

/// Fade in / out (0.4 s) for every visual layer the commands add. `enter:
/// "none"` / `exit: "none"` on the component switch a side off. [skip]: ids
/// left alone (track mattes); [skipIn]: ids with their own reveal.
List<Map<String, dynamic>> _lyFade(_B b, List<Map<String, dynamic>> cmds,
    {bool fadeIn = true, bool fadeOut = true, Set<String> skip = const <String>{}, Set<String> skipIn = const <String>{}}) {
  final out = <Map<String, dynamic>>[];
  final doIn = fadeIn && b.c['enter'] != 'none', doOut = fadeOut && b.c['exit'] != 'none';
  for (final cmd in List.of(cmds)) {
    if (cmd['op'] != 'add_layer' || cmd['type'] == 'null' || cmd['type'] == 'audio') continue;
    final id = '${cmd['id']}';
    if (skip.contains(id)) continue;
    if (doIn && !skipIn.contains(id)) out.add({'op': 'animate_in', 'layer': id, 'preset': 'fade', 'duration': 0.4});
    if (doOut) out.add({'op': 'animate_out', 'layer': id, 'preset': 'fade', 'duration': 0.4});
  }
  return out;
}

/// Value at [t] of keys [[time, value, ease code]] (0 linear, 1 easy ease,
/// 2 ease out), evaluated exactly like the keyframes the builder writes.
double _lyEval(List<List<double>> keys, double t) {
  if (t <= keys.first[0]) return keys.first[1];
  if (t >= keys.last[0]) return keys.last[1];
  for (int i = 0; i + 1 < keys.length; i++) {
    final a = keys[i], z = keys[i + 1];
    if (t < z[0]) {
      final span = z[0] - a[0];
      final x = span <= 0 ? 1.0 : (t - a[0]) / span;
      final e = a[2] == 1 ? Easing.easyEase : (a[2] == 2 ? Easing.easeOut : Easing.linear);
      return a[1] + (z[1] - a[1]) * e.transform(x);
    }
  }
  return keys.last[1];
}

String _lyEaseName(double code) => code == 1 ? 'easy_ease' : (code == 2 ? 'ease_out' : 'linear');

// --------------------------------------------------------- ring_carousel

/// N cards on a real 3D ring. The ring turns and settles on each card in
/// turn (the active card is at true size in front); cards on the far half
/// turn to face the centre, so every photo stays readable, and are dimmed.
List<Map<String, dynamic>> _ringCarousel(_B b0, Project p) {
  final items = _lyItems(b0, p, fallback: 6, max: 12);
  final n = items.length;
  final b = _lyWithDur(b0, math.max(4.0, n * b0.n('dwell', 1.6) + 0.9));
  final w = b.w, h = b.h;
  final dir = b.str('direction', 'left') == 'right' ? -1.0 : 1.0;
  final pw = b.f('card_width', n <= 4 ? w * 0.2 : w * 0.17, w);
  final ph = pw * b.n('aspect', 1.25).clamp(0.4, 2.5).toDouble();
  final need = n < 3 ? pw * 1.2 : pw * 1.18 / (2 * math.sin(math.pi / n));
  final radius = b.f('radius', math.max(w * 0.22, need), w);
  final tilt = b.n('tilt', 9);
  final dim = b.n('dim', 58).clamp(0.0, 95.0).toDouble();
  final accent = b.str('color', '#C62828');
  final step = 360.0 / n;

  // Front angle A(t): card i is in front when A == i * step. A short spin-in,
  // then per card: a slow drift through the stop and an eased move to the next.
  final intro = math.min(0.9, b.dur * 0.2);
  final per = (b.dur - intro) / n;
  final mv = math.min(1.0, per * 0.45);
  const drift = 2.5;
  final keys = <List<double>>[
    [b.start, -55, 2],
  ];
  final leaves = <double>[];
  for (int k = 0; k < n; k++) {
    final ta = b.start + intro + k * per;
    final tl = k == n - 1 ? b.end : ta + per - mv;
    keys.add([ta, k * step - drift, 0]);
    keys.add([tl, k * step + drift, 1]);
    leaves.add(tl);
  }

  final cmds = b.group('Ring Carousel', x: b.f('x', w / 2, w), y: b.f('y', h / 2, h));
  final ring = b.id('ring');
  // The ring centre sits behind the frame plane so that, with the tilt, the
  // front card lands at (0, 0, 0): true size, centred.
  final tr = tilt * math.pi / 180;
  cmds.addAll(_lyNul3(b, 'ring', [0, -radius * math.sin(tr), radius * math.cos(tr)], name: 'Ring'));
  for (final k in keys) {
    cmds.add(_lyKf(ring, 'rotation', k[0], [tilt, -dir * k[1], 0], _lyEaseName(k[2])));
  }
  cmds.add(_lyKf(ring, 'scale', b.start, [90, 90, 90], 'ease_out'));
  cmds.add(_lyKf(ring, 'scale', b.start + intro, [100, 100, 100], 'linear'));
  cmds.add(_lyKf(ring, 'scale', b.end, [105, 105, 105]));

  for (int i = 0; i < n; i++) {
    final it = items[i];
    final card = b.id('c$i'), face = b.id('c${i}_f'), shade = b.id('c${i}_shade');
    final phi = dir * i * step;
    final pr = phi * math.pi / 180;
    cmds.addAll(_lyNul3(b, 'c$i', [-radius * math.sin(pr), 0, -radius * math.cos(pr)], parent: ring, name: 'Card ${i + 1}'));
    cmds.add(b.setp(card, 'rotation', [0, phi, 0]));
    cmds.addAll(_lyNul3(b, 'c${i}_f', [0, 0, 0], parent: card, name: 'Card ${i + 1} face'));
    cmds.addAll(_lyCard(b, 'c$i', it, pw, ph, parent: face, is3d: true, accent: accent));
    final size = _lyCardSize(it, pw, ph);
    cmds.add({
      ...b.shape('c${i}_shade', 'rect', size[0], size[1], 0, 0, fill: '#000000', corner: pw * 0.012),
      'name': 'Card ${i + 1} dim', 'parent': face, 'is3d': true, 'position': [0, 0, -3.0],
    });

    // cos of the card's angle from the front: < 0 on the far half of the ring.
    double cosA(double t) => math.cos((i * step - _lyEval(keys, t)) * math.pi / 180);

    // Far half: the face turns 180° (at the edge-on moment, so it is not seen).
    var back = cosA(b.start) < 0;
    cmds.add(_lyKf(face, 'rotation', b.start, [0, back ? 180 : 0, 0], 'hold'));
    const dt = 1 / 60;
    for (double t = b.start + dt; t <= b.end; t += dt) {
      if ((cosA(t) < 0) == back) continue;
      var lo = t - dt, hi = t;
      for (int q = 0; q < 14; q++) {
        final mid = (lo + hi) / 2;
        if ((cosA(mid) < 0) == back) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      back = !back;
      cmds.add(_lyKf(face, 'rotation', hi, [0, back ? 180 : 0, 0], 'hold'));
    }

    // Dim by depth (sampled; samples on flat stretches are dropped).
    final t0 = b.start + 0.45, t1 = b.end - 0.5;
    if (dim > 0 && t1 > t0) {
      const sdt = 1 / 12;
      final ts = <double>[for (double t = t0; t < t1; t += sdt) t, t1];
      final vs = <double>[for (final t in ts) dim * (1 - cosA(t)) / 2];
      for (int j = 0; j < ts.length; j++) {
        final keep = j == 0 || j == ts.length - 1 || (vs[j] - vs[j - 1]).abs() > 0.35 || (vs[j + 1] - vs[j]).abs() > 0.35;
        if (keep) cmds.add(_lyKf(shade, 'opacity', ts[j], vs[j], 'linear'));
      }
    } else {
      cmds.add(b.setp(shade, 'opacity', dim * (1 - cosA(b.start + intro)) / 2));
    }
  }
  for (int k = 0; k + 1 < n; k++) {
    final s = _dhSfx(b, 'swoosh_short', leaves[k] + mv / 2);
    if (s != null) cmds.add(s);
  }
  cmds.addAll(_lyFade(b, cmds));
  return cmds;
}

// --------------------------------------------------------------- tv_wall

/// A stacked pyramid (or grid) of old CRT sets, each showing one item with
/// scan lines, tube glare and glow; the sets switch on one by one and the
/// wall pushes in slowly.
List<Map<String, dynamic>> _tvWall(_B b0, Project p) {
  final items = _lyItems(b0, p, fallback: 6, max: 15);
  final n = items.length;
  final b = _lyWithDur(b0, 6);
  final w = b.w, h = b.h;
  // Sets per row, bottom row first.
  final rows = <int>[];
  if (b.str('layout', 'pyramid') == 'grid') {
    final cols = b.n('cols', math.sqrt(n).ceil()).round().clamp(1, n).toInt();
    for (int left = n; left > 0; left -= cols) {
      rows.add(math.min(cols, left));
    }
  } else {
    var k = 1;
    while (k * (k + 1) / 2 < n) {
      k++;
    }
    var left = n;
    for (int size = k; left > 0 && size > 0; size--) {
      final c = math.min(size, left);
      rows.add(c);
      left -= c;
    }
  }
  final maxRow = rows.reduce(math.max);
  final tvW = b.f('tv_width', math.min(w * 0.86 / maxRow, h * 0.84 / (rows.length * 0.8)), w);
  final tvH = tvW * 0.8;
  final pitchX = tvW * 1.01, pitchY = tvH * 0.985;
  final total = rows.length * pitchY;
  final scan = b.n('scanlines', 34).clamp(0.0, 100.0).toDouble();
  final tintAmount = b.n('tint_amount', 14);
  final rnd = math.Random(_evSeed(b.id('tv')));
  final cmds = <Map<String, dynamic>>[];
  if (b.c['bg'] is String) cmds.add(b.backdrop('bg', '${b.c['bg']}', color2: _shade('${b.c['bg']}', 0.45)));
  cmds.addAll(b.group('TV Wall', x: b.f('x', w / 2, w), y: b.f('y', h / 2, h)));
  final sw = tvW * 0.7, sh = tvH * 0.72, sx = -tvW * 0.085;
  var i = 0;
  // Top row first, so the items read left to right, top to bottom.
  for (int r = rows.length - 1; r >= 0; r--) {
    final cy = total / 2 - pitchY * (r + 0.5);
    for (int q = 0; q < rows[r]; q++, i++) {
      final it = items[i];
      final tv = 'tv$i', tid = b.id(tv), pid = b.id('${tv}_pic');
      final cx = (q - (rows[r] - 1) / 2) * pitchX + (rnd.nextDouble() - 0.5) * tvW * 0.03;
      Map<String, dynamic> inTv(Map<String, dynamic> m) => {...m, 'parent': tid};
      cmds.addAll(b.nul(tv, cx, cy, name: 'TV ${i + 1}'));
      cmds.add(b.setp(tid, 'rotation', [0, 0, (rnd.nextDouble() - 0.5) * 2.2]));
      cmds.add(inTv(b.shape('${tv}_body', 'rect', tvW, tvH, 0, 0, fill: '#3A2E25', fill2: '#15110D', corner: tvW * 0.05)));
      cmds.add(b.fx(b.id('${tv}_body'), 'shadow', {'distance': 14, 'angle': 110, 'blur': 22, 'opacity': 65}));
      cmds.add(inTv(b.shape('${tv}_tube', 'rect', sw * 1.04, sh * 1.05, sx, 0, fill: '#050607', corner: tvW * 0.06)));
      // Picture: switches on as a thin line that opens up.
      final m = it.media;
      final s = (m == null ? 1.0 : _lyCover(m, sw, sh)) * 100;
      cmds.addAll(_lyPhoto(b, '${tv}_pic', m, sx, 0, sw, sh, parent: tid, ph1: '#5E7C8A', ph2: '#1B2A33'));
      cmds.add(b.fx(pid, 'color', {'saturation': -22, 'contrast': 12, 'brightness': 4}));
      final tint = '${it.spec['tint'] ?? b.str('tint', '#9FD8FF')}';
      if (tint.startsWith('#')) {
        if (tintAmount > 0) cmds.add(b.fx(pid, 'tint', {'color': tint, 'amount': tintAmount}));
      } else if (tint == 'mono' || tintAmount > 0) {
        // Named tints (mono, red, gold …) as on panel_collage.
        cmds.addAll(_lyTint(b, pid, tint, tintAmount));
      }
      cmds.add(b.fx(pid, 'flicker', {'amount': 10}));
      if (b.flag('glow', true)) cmds.add(b.fx(pid, 'glow', {'amount': 28, 'radius': 14}));
      final tOn = b.start + math.min(0.25 + i * 0.11, b.dur * 0.4);
      cmds.add(_lyKf(pid, 'scale', b.start, [0, 0, 100], 'hold'));
      cmds.add(_lyKf(pid, 'scale', tOn, [s, s * 0.03, 100], 'ease_out'));
      cmds.add(_lyKf(pid, 'scale', tOn + 0.2, [s, s, 100]));
      if (it.label.isNotEmpty) {
        final fs = sh * 0.085;
        final cw = math.min(sw * 0.9, it.label.length * fs * 0.62 + fs * 1.2);
        final lx = sx - sw / 2 + cw / 2 + sw * 0.04, ly = sh / 2 - fs * 1.5;
        cmds.add(inTv(b.shape('${tv}_chip', 'rect', cw, fs * 1.7, lx, ly, fill: '#D9101010', corner: fs * 0.2)));
        cmds.add(inTv(b.text('${tv}_label', it.label.toUpperCase(), cw, fs * 1.7, lx, ly, fs, color: '#FFFFFF', weight: 800)));
        for (final part in ['${tv}_chip', '${tv}_label']) {
          cmds.add(_lyKf(b.id(part), 'scale', b.start, [0, 0, 100], 'hold'));
          cmds.add(_lyKf(b.id(part), 'scale', tOn + 0.25, [100, 100, 100]));
        }
      }
      // Scan lines, tube glare, bezel, knobs and speaker grille.
      if (scan > 0) {
        final pitch = math.max(3.0, sh / 46);
        final lines = <List<double>>[
          for (double y = -sh / 2 + pitch / 2; y < sh / 2; y += pitch) [sx - sw / 2, y, sx + sw / 2, y],
        ];
        cmds.add({
          'op': 'add_layer', 'type': 'shape', 'id': b.id('${tv}_scan'), 'name': 'Scan lines', 'parent': tid,
          'start': b.start, 'duration': b.dur, 'rings': lines, 'closed': false, 'fill': 'none',
          'stroke': '#000000', 'stroke_width': pitch * 0.42, 'position': [sx, 0, 0],
        });
        cmds.add(b.setp(b.id('${tv}_scan'), 'opacity', scan));
      }
      cmds.add(inTv(b.shape('${tv}_glare', 'rect', sw, sh, sx, 0, fill: '#26FFFFFF', fill2: '#00FFFFFF')));
      cmds.add(inTv(b.shape('${tv}_bezel', 'rect', sw * 1.04, sh * 1.05, sx, 0, fill: 'none', stroke: '#0A0A0A', strokeWidth: tvW * 0.028, corner: tvW * 0.06)));
      cmds.add(inTv(b.shape('${tv}_k1', 'ellipse', tvW * 0.07, tvW * 0.07, tvW * 0.4, -tvH * 0.22, fill: '#1A1A1A', stroke: '#8A7A6A', strokeWidth: tvW * 0.008)));
      cmds.add(inTv(b.shape('${tv}_k2', 'ellipse', tvW * 0.07, tvW * 0.07, tvW * 0.4, -tvH * 0.04, fill: '#1A1A1A', stroke: '#8A7A6A', strokeWidth: tvW * 0.008)));
      final grille = <List<double>>[
        for (int g = 0; g < 5; g++) [tvW * 0.365, tvH * (0.14 + g * 0.045), tvW * 0.435, tvH * (0.14 + g * 0.045)],
      ];
      cmds.add({
        'op': 'add_layer', 'type': 'shape', 'id': b.id('${tv}_grille'), 'name': 'Speaker', 'parent': tid,
        'start': b.start, 'duration': b.dur, 'rings': grille, 'closed': false, 'fill': 'none',
        'stroke': '#0B0B0B', 'stroke_width': tvW * 0.009, 'position': [tvW * 0.4, tvH * 0.23, 0],
      });
    }
  }
  // Slow push-in on the whole wall.
  final base = b.c['scale'] is num ? (b.c['scale'] as num).toDouble() : 100.0;
  final push = base * (1 + b.n('push', 9) / 100);
  cmds.add(_lyKf(b.g, 'scale', b.start, [base, base, 100], 'linear'));
  cmds.add(_lyKf(b.g, 'scale', b.end, [push, push, 100]));
  cmds.addAll(_lyFade(b, cmds));
  return cmds;
}

// --------------------------------------------------------- panel_collage

/// The frame split into slanted panels, one item per panel, each with its
/// own tint (red / green / mono …). Panels slide in along the slant,
/// staggered; the dividers draw on.
List<Map<String, dynamic>> _panelCollage(_B b0, Project p) {
  final items = _lyItems(b0, p, fallback: 3, max: 6);
  final n = items.length;
  final b = _lyWithDur(b0, 5);
  final w = b.w, h = b.h;
  final tanA = math.tan(b.n('angle', 12).clamp(-35.0, 35.0).toDouble() * math.pi / 180);
  final stagger = b.n('stagger', 0.14);
  final from = b.str('from', 'alternate');
  final lineColor = b.str('line_color', '#F4F0E6');
  final lineW = b.f('line_width', w * 0.005, w);
  final amount = b.n('tint_amount', 88);
  final fs = b.f('label_size', h * 0.042, h);
  const cycle = ['red', 'green', 'mono', 'blue', 'gold', 'teal'];
  // x of divider j (0 = left frame edge, n = right frame edge) at height y.
  double edge(int j, double y) => j <= 0 ? 0.0 : (j >= n ? w : w * j / n + tanA * (h / 2 - y));
  final cmds = b.group('Panel Collage', x: 0, y: 0);
  final mattes = <String>{};
  for (int i = 0; i < n; i++) {
    final it = items[i];
    final pn = 'p$i', pid = b.id(pn), mid = b.id('${pn}_matte');
    final l0 = edge(i, 0), r0 = edge(i + 1, 0), l1 = edge(i, h), r1 = edge(i + 1, h);
    final minX = math.min(l0, l1), maxX = math.max(r0, r1);
    final tint = '${it.spec['tint'] ?? cycle[i % cycle.length]}';
    final m = it.media;
    final pair = _lyTintPair(tint);
    cmds.addAll(b.nul(pn, 0, 0, name: 'Panel ${i + 1}'));
    cmds.add({
      'op': 'add_layer', 'type': 'shape', 'id': mid, 'name': m == null ? 'Panel ${i + 1} fill' : 'Panel ${i + 1} matte', 'parent': pid,
      'start': b.start, 'duration': b.dur, 'rings': [
        [l0, 0.0, r0, 0.0, r1, h, l1, h],
      ],
      'closed': true,
      'fill': m != null ? '#FFFFFF' : (pair == null ? '#6E6E6E' : _shade(pair[1], 0.6)),
      if (m == null) 'fill2': pair == null ? '#161616' : pair[0],
      'stroke': 'none', 'stroke_width': 0,
    });
    if (m != null) {
      mattes.add(mid);
      final lid = b.id('${pn}_img');
      final k = _lyCover(m, maxX - minX, h) * 1.05;
      cmds.add(b.media('${pn}_img', m, (minX + maxX) / 2, h / 2, widthPx: m.width * k, parent: pid));
      cmds.add({'op': 'update_layer', 'layer': lid, 'matte': {'layer': mid, 'mode': 'alpha'}});
      cmds.addAll(_lyTint(b, lid, tint, amount));
      // Slow push inside the panel: nothing stands still.
      cmds.add(_lyKf(lid, 'scale', b.start, [k * 100, k * 100, 100], 'linear'));
      cmds.add(_lyKf(lid, 'scale', b.end, [k * 107, k * 107, 100]));
    }
    if (it.label.isNotEmpty) {
      final ly = h * 0.86;
      final lx0 = edge(i, ly), lx1 = edge(i + 1, ly);
      cmds.add({
        ...b.text('${pn}_label', it.label.toUpperCase(), (lx1 - lx0) * 0.86, fs * 1.4, (lx0 + lx1) / 2, ly, fs, color: '#FFFFFF', weight: 900),
        'parent': pid, 'shadow': true,
      });
    }
    // Slide in along the slant so neighbours stay edge to edge.
    final ti = b.start + i * stagger;
    final List<double> off;
    if (from == 'left' || from == 'right') {
      off = [(from == 'left' ? -1 : 1) * w * 1.15, 0, 0];
    } else {
      final dy = (from == 'top' || (from == 'alternate' && i.isEven) ? -1 : 1) * h * 1.12;
      off = [-tanA * dy, dy, 0];
    }
    cmds.add(_lyKf(pid, 'position', ti, off, _lyExpoOut));
    cmds.add(_lyKf(pid, 'position', ti + 0.75, [0, 0, 0]));
  }
  if (lineW > 0) {
    for (int j = 1; j < n; j++) {
      final did = b.id('div$j');
      final td = b.start + j * stagger + 0.3;
      cmds.add(b.path('div$j', [
        [edge(j, 0), 0.0],
        [edge(j, h), h],
      ], stroke: lineColor, width: lineW));
      cmds.add(_lyKf(did, 'trim', td, j.isEven ? [0, 0] : [100, 100], 'ease_out'));
      cmds.add(_lyKf(did, 'trim', td + 0.5, [0, 100]));
    }
  }
  final s = _dhSfx(b, 'whoosh', b.start + 0.1);
  if (s != null) cmds.add(s);
  cmds.addAll(_lyFade(b, cmds, fadeIn: false, skip: mattes));
  return cmds;
}

// --------------------------------------------------------------- fan_out

/// A pile of cards (photos, leaflets, products) seen top-down that fans out
/// or deals itself into a neat arrangement; `reverse` gathers it back.
List<Map<String, dynamic>> _fanOut(_B b0, Project p) {
  final items = _lyItems(b0, p, fallback: 6, max: 14);
  final n = items.length;
  final b = _lyWithDur(b0, 5);
  final w = b.w, h = b.h;
  final style = b.str('style', 'fan');
  final fan = style != 'grid' && style != 'row';
  final reverse = b.flag('reverse', false);
  final aspect = b.n('aspect', 1.3).clamp(0.4, 2.5).toDouble();
  final rows = style == 'grid' ? (n <= 4 ? 1 : (n <= 10 ? 2 : 3)) : 1;
  final cols = (n / rows).ceil();
  final defW = fan
      ? math.min(h * 0.2, w * 0.78 / (n * 0.6 + 0.6))
      : math.min(w * 0.84 / (cols * 1.14), h * 0.8 / (rows * (aspect + 0.2) * 1.12));
  final pw = b.f('card_width', defW, w);
  final ph = pw * aspect;
  final accent = b.str('color', '#C62828');
  final stagger = b.n('stagger', 0.07);
  const travel = 0.8;
  final spread = b.n('spread', math.min(84.0, 16.0 * (n - 1)));
  final rr = n < 2 || spread <= 0 ? pw * 2 : 0.62 * pw * (n - 1) * 180 / (math.pi * spread);
  final sag = rr * (1 - math.cos(spread / 2 * math.pi / 180));
  final rnd = math.Random(_evSeed(b.id('fan')));
  final t0 = reverse ? math.max(b.start + 0.4, b.end - 0.6 - travel - n * stagger) : b.start + math.min(0.45, b.dur * 0.15);
  final cmds = b.group('Fan Out', x: b.f('x', w / 2, w), y: b.f('y', h / 2, h));
  for (int i = 0; i < n; i++) {
    final it = items[i];
    final cid = b.id('c$i');
    // Neat place.
    final double nx, ny, nr;
    if (fan) {
      final a = n < 2 ? 0.0 : (i / (n - 1) - 0.5) * spread;
      nx = rr * math.sin(a * math.pi / 180);
      ny = rr * (1 - math.cos(a * math.pi / 180)) - sag / 2;
      nr = a;
    } else {
      final r = i ~/ cols, q = i % cols;
      final inRow = r == rows - 1 ? n - cols * (rows - 1) : cols;
      nx = (q - (inRow - 1) / 2) * pw * 1.14;
      ny = (r - (rows - 1) / 2) * pw * (aspect + 0.2) * 1.12;
      nr = (rnd.nextDouble() - 0.5) * 3;
    }
    // Place in the pile.
    final px = (rnd.nextDouble() - 0.5) * pw * 0.14, py = (rnd.nextDouble() - 0.5) * pw * 0.14;
    final pr = (rnd.nextDouble() - 0.5) * 26;
    final a = reverse ? [nx, ny, nr] : [px, py, pr];
    final z = reverse ? [px, py, pr] : [nx, ny, nr];
    // The top card leaves the pile first; the bottom card returns first.
    final ti = t0 + (reverse ? i : n - 1 - i) * stagger;
    cmds.addAll(b.nul('c$i', a[0], a[1], name: 'Card ${i + 1}'));
    cmds.addAll(_lyCard(b, 'c$i', it, pw, ph, parent: cid, accent: accent));
    cmds.add(_lyKf(cid, 'position', ti, [a[0], a[1], 0], _lyExpoOut));
    cmds.add(_lyKf(cid, 'position', ti + travel, [z[0], z[1], 0]));
    cmds.add(_lyKf(cid, 'rotation', ti, [0, 0, a[2]], _lyExpoOut));
    cmds.add(_lyKf(cid, 'rotation', ti + travel, [0, 0, z[2]]));
    // A small lift while the card travels.
    cmds.add(_lyKf(cid, 'scale', ti, [100, 100, 100], 'ease_out'));
    cmds.add(_lyKf(cid, 'scale', ti + travel * 0.35, [107, 107, 100], 'easy_ease'));
    cmds.add(_lyKf(cid, 'scale', ti + travel, [100, 100, 100]));
  }
  final base = b.c['scale'] is num ? (b.c['scale'] as num).toDouble() : 100.0;
  cmds.add(_lyKf(b.g, 'scale', b.start, [base, base, 100], 'linear'));
  cmds.add(_lyKf(b.g, 'scale', b.end, [base * 1.05, base * 1.05, 100]));
  final s = _dhSfx(b, 'paper', t0);
  if (s != null) cmds.add(s);
  cmds.addAll(_lyFade(b, cmds));
  return cmds;
}

// ---------------------------------------------------------- versus_split

num? _lyNum(dynamic v) => v is num ? v : (v is String ? num.tryParse(v.replaceAll(',', '').trim()) : null);

/// Two sides and a centre divider that draws on. Each side: portrait print,
/// name and up to 4 stat rows that count up with a comparison bar; one side
/// can dim.
List<Map<String, dynamic>> _versusSplit(_B b0, Project p) {
  final b = _lyWithDur(b0, 6);
  final w = b.w, h = b.h;
  final sides = [
    b.c['a'] is Map ? Map<String, dynamic>.from(b.c['a'] as Map) : <String, dynamic>{},
    b.c['b'] is Map ? Map<String, dynamic>.from(b.c['b'] as Map) : <String, dynamic>{},
  ];
  final shared = b.specs('stats', 'label');
  List<Map<String, dynamic>> rowsOf(int i) {
    final own = sides[i]['stats'];
    final out = <Map<String, dynamic>>[];
    if (own is List) {
      for (final r in own) {
        if (r is Map) out.add(Map<String, dynamic>.from(r));
      }
    } else {
      for (final r in shared) {
        out.add({...r, 'value': r[i == 0 ? 'a' : 'b']});
      }
    }
    return out.length > 4 ? out.sublist(0, 4) : out;
  }

  final stats = [rowsOf(0), rowsOf(1)];
  final nRows = math.max(stats[0].length, stats[1].length);
  // Largest value of each row (either side): the full bar length.
  final maxV = <double>[
    for (int r = 0; r < nRows; r++)
      [
        for (int i = 0; i < 2; i++)
          if (r < stats[i].length) (_lyNum(stats[i][r]['value']) ?? 0).abs().toDouble(),
      ].fold<double>(0, math.max),
  ];
  final colors = ['${sides[0]['color'] ?? '#C62828'}', '${sides[1]['color'] ?? '#1F5FA8'}'];
  final dv = b.c['divider'] is Map ? Map<String, dynamic>.from(b.c['divider'] as Map) : const <String, dynamic>{};
  final dColor = '${dv['color'] ?? '#F4F0E6'}';
  final dWidth = (dv['width'] as num?)?.toDouble() ?? w * 0.004;
  final tanA = math.tan(b.n('angle', 6).clamp(-30.0, 30.0).toDouble() * math.pi / 180);
  final d0 = [w / 2 + tanA * h / 2, 0.0], d1 = [w / 2 - tanA * h / 2, h];
  final halves = <List<double>>[
    [0, 0, d0[0], 0, d1[0], h, 0, h],
    [d0[0], 0, w, 0, w, h, d1[0], h],
  ];
  final count = math.max(0.2, b.n('count', 1.1));
  final pw = b.f('portrait_width', w * 0.19, w), ph = pw * 1.22;
  final py = h * 0.34;
  final nfs = b.f('name_size', h * 0.05, h), rfs = b.f('stat_size', h * 0.03, h);
  final cmds = b.group('Versus Split', x: 0, y: 0);
  Map<String, dynamic> half(String part, int i, String name, String fill, {String? fill2}) => {
        'op': 'add_layer', 'type': 'shape', 'id': b.id(part), 'name': name, 'parent': b.g, 'start': b.start, 'duration': b.dur,
        'rings': [halves[i]], 'closed': true, 'fill': fill, if (fill2 != null) 'fill2': fill2, 'stroke': 'none', 'stroke_width': 0,
      };
  if (b.c['bg'] != false) {
    for (int i = 0; i < 2; i++) {
      cmds.add(half('bg$i', i, 'Side ${i == 0 ? 'A' : 'B'}', _shade(colors[i], 0.34), fill2: _shade(colors[i], 0.1)));
    }
  }
  for (int i = 0; i < 2; i++) {
    final side = sides[i];
    final cx = i == 0 ? w * 0.25 : w * 0.75;
    final sgn = i == 0 ? -1.0 : 1.0;
    final te = b.start + 0.2 + i * 0.12;
    // Portrait print: slides in from its own edge, then keeps drifting inwards.
    final mv = side['media'];
    final m = mv is String ? p.media[mv] : null;
    final port = 's$i', portId = b.id(port);
    cmds.addAll(b.nul(port, cx, py, name: 'Portrait ${i == 0 ? 'A' : 'B'}'));
    cmds.add(b.setp(portId, 'rotation', [0, 0, sgn * 1.6]));
    cmds.addAll(_lyCard(b, port, _LyItem(m != null && m.type != MediaType.audio ? m : null, '', const <String, dynamic>{}), pw, ph, parent: portId));
    cmds.add(_lyKf(portId, 'position', te, [cx + sgn * w * 0.42, py, 0], _lyExpoOut));
    cmds.add(_lyKf(portId, 'position', te + 0.7, [cx, py, 0], 'linear'));
    cmds.add(_lyKf(portId, 'position', math.max(te + 0.8, b.end), [cx - sgn * w * 0.008, py - h * 0.006, 0]));
    // Name + accent underline.
    final name = '${side['name'] ?? ''}';
    final ny = py + ph / 2 + h * 0.075;
    if (name.isNotEmpty) {
      cmds.add({...b.text('name$i', name.toUpperCase(), w * 0.42, nfs * 1.4, cx, ny, nfs, color: '#FFFFFF', weight: 900), 'shadow': true});
      cmds.addAll(_dhPop(b, b.id('name$i'), te + 0.45, over: 106, dur: 0.3));
      final uw = math.min(w * 0.3, name.length * nfs * 0.62);
      cmds.add(b.shape('rule$i', 'rect', uw, math.max(2.0, nfs * 0.09), cx, ny + nfs * 0.85, fill: colors[i]));
      cmds.add(_lyKf(b.id('rule$i'), 'scale', te + 0.6, [0, 100, 100], 'ease_out'));
      cmds.add(_lyKf(b.id('rule$i'), 'scale', te + 1.0, [100, 100, 100]));
    }
    // Stat rows: label left, counting value right, comparison bar under them.
    final rows = stats[i];
    final rw = w * 0.34, x0 = cx - rw / 2;
    final ry0 = ny + nfs * 1.9;
    final rstep = math.min(rfs * 2.5, (h * 0.95 - ry0) / math.max(1, rows.length));
    for (int r = 0; r < rows.length; r++) {
      final row = rows[r];
      final y = ry0 + r * rstep;
      final tr = te + 0.9 + r * 0.22;
      final v = _lyNum(row['value']);
      final dec = (row['decimals'] as num?)?.toInt() ?? (v == null || v == v.roundToDouble() ? 0 : 1);
      cmds.add({
        ...b.text('s${i}_l$r', '${row['label'] ?? ''}'.toUpperCase(), rw * 0.6, rfs * 1.4, x0 + rw * 0.3, y, rfs * 0.8, color: '#C9CED6', weight: 600, align: 'left'),
        'name': 'Stat label',
      });
      cmds.add({
        ...b.text('s${i}_v$r', v == null ? '${row['value'] ?? ''}' : '', rw * 0.4, rfs * 1.4, x0 + rw * 0.8, y, rfs, color: '#FFFFFF', weight: 900, align: 'right'),
        'name': 'Stat value',
        if (v != null)
          'counter': {
            'from': 0, 'to': v, 'decimals': dec, 'prefix': '${row['prefix'] ?? ''}', 'suffix': '${row['unit'] ?? row['suffix'] ?? ''}',
            'delay': tr - b.start, 'duration': count,
          },
      });
      cmds.addAll(_dhPop(b, b.id('s${i}_l$r'), tr, over: 104, dur: 0.25));
      cmds.addAll(_dhPop(b, b.id('s${i}_v$r'), tr, over: 104, dur: 0.25));
      final by = y + rfs * 0.95, bh = math.max(2.0, rfs * 0.12);
      cmds.add(b.shape('s${i}_t$r', 'rect', rw, bh, cx, by, fill: '#2EFFFFFF', corner: bh / 2));
      cmds.add(_lyKf(b.id('s${i}_t$r'), 'scale', tr, [0, 100, 100], 'ease_out'));
      cmds.add(_lyKf(b.id('s${i}_t$r'), 'scale', tr + 0.35, [100, 100, 100]));
      if (v != null && maxV[r] > 0) {
        final fw = rw * (v.abs() / maxV[r]).clamp(0.03, 1.0).toDouble();
        final fid = b.id('s${i}_f$r');
        cmds.add(b.shape('s${i}_f$r', 'rect', fw, bh, x0 + fw / 2, by, fill: colors[i], corner: bh / 2));
        cmds.add(b.setp(fid, 'anchor', [0, bh / 2, 0]));
        cmds.add(b.setp(fid, 'position', [x0, by, 0]));
        cmds.add(_lyKf(fid, 'scale', tr + 0.1, [0, 100, 100], 'ease_out'));
        cmds.add(_lyKf(fid, 'scale', tr + 0.1 + count, [100, 100, 100]));
      }
    }
  }
  // One side dims (the loser, or the side not being talked about).
  final skipIn = <String>{};
  final dim = b.str('dim', 'none').toLowerCase();
  if (dim == 'a' || dim == 'b') {
    final td = math.max(b.start, math.min(b.start + b.n('dim_at', math.max(1.5, b.dur * 0.55)), b.end - 1.2));
    cmds.add(half('dim', dim == 'a' ? 0 : 1, 'Dim side ${dim.toUpperCase()}', '#000000'));
    cmds.add(_lyKf(b.id('dim'), 'opacity', td, 0, 'easy_ease'));
    cmds.add(_lyKf(b.id('dim'), 'opacity', td + 0.6, b.n('dim_amount', 62).clamp(0.0, 100.0).toDouble()));
    skipIn.add(b.id('dim'));
  }
  // Divider draws on from the middle; badge pops on it.
  cmds.add(b.path('divider', [d0, d1], stroke: dColor, width: dWidth));
  cmds.add(_lyKf(b.id('divider'), 'trim', b.start, [50, 50], 'ease_out'));
  cmds.add(_lyKf(b.id('divider'), 'trim', b.start + 0.45, [0, 100]));
  cmds.add(b.fx(b.id('divider'), 'glow', {'amount': 35, 'radius': 12}));
  final badge = b.c['badge'] == false ? '' : b.str('badge', 'VS');
  if (badge.isNotEmpty) {
    final r = h * 0.055;
    final bid = b.id('badge');
    cmds.addAll(b.nul('badge', w / 2 + tanA * (h / 2 - py), py, name: 'Badge'));
    cmds.add({...b.shape('badge_disc', 'ellipse', r * 2, r * 2, 0, 0, fill: '#111214', stroke: dColor, strokeWidth: r * 0.1), 'parent': bid});
    cmds.add({...b.text('badge_txt', badge.toUpperCase(), r * 2, r * 1.2, 0, 0, r * 0.8, color: '#FFFFFF', weight: 900), 'parent': bid});
    cmds.addAll(_dhPop(b, bid, b.start + 0.5, over: 118, dur: 0.32));
  }
  final s = _dhSfx(b, 'whoosh', b.start + 0.1);
  if (s != null) cmds.add(s);
  cmds.addAll(_lyFade(b, cmds, skipIn: skipIn));
  return cmds;
}

// ------------------------------------------------------ photo_ring_orbit

/// Round portraits orbiting a central emblem / logo, joined to it by
/// threads. The orbit plane is tilted in real 3D (near portraits are larger
/// and pass in front of the emblem); the portraits always face the viewer.
List<Map<String, dynamic>> _photoRingOrbit(_B b0, Project p) {
  final items = _lyItems(b0, p, fallback: 6, max: 12);
  final n = items.length;
  final b = _lyWithDur(b0, 7);
  final w = b.w, h = b.h;
  final tilt = b.n('tilt', 28).clamp(0.0, 70.0).toDouble();
  final cosT = math.max(0.3, math.cos(tilt * math.pi / 180));
  final radius = b.f('radius', h * 0.34, h);
  final size = b.f('size', math.min(h * 0.17, radius * 2 * math.sin(math.pi / math.max(2, n)) * 0.8), h);
  final cSize = b.f('center_size', h * 0.24, h);
  final accent = b.str('color', '#E9C46A');
  final threadColor = b.str('thread_color', accent);
  final sweep = b.n('speed', 12) * (b.str('direction', 'cw') == 'ccw' ? -1 : 1) * b.dur;
  final a0 = b.n('start_angle', -90);
  final lineW = math.max(1.5, h * 0.0022);
  final cmds = b.group('Photo Ring Orbit', x: b.f('x', w / 2, w), y: b.f('y', h / 2, h));
  final plane = b.id('plane'), orbit = b.id('orbit'), hub = b.id('hub');
  Map<String, dynamic> put(Map<String, dynamic> m, String parent, double z) {
    final pos = m['position'] as List;
    return {...m, 'parent': parent, 'is3d': true, 'position': [pos[0], pos[1], z]};
  }

  // Tilted plane (bottom of the ring towards the viewer) → turning orbit.
  cmds.addAll(_lyNul3(b, 'plane', [0, 0, 0], name: 'Orbit plane'));
  cmds.add(b.setp(plane, 'rotation', [-tilt, 0, 0]));
  cmds.addAll(_lyNul3(b, 'orbit', [0, 0, 0], parent: plane, name: 'Orbit'));
  cmds.add(_lyKf(orbit, 'rotation', b.start, [0, 0, 0], 'linear'));
  cmds.add(_lyKf(orbit, 'rotation', b.end, [0, 0, sweep]));
  if (b.flag('guide', true)) {
    cmds.add({
      ...put(b.shape('guide', 'ellipse', radius * 2, radius * 2, 0, 0, fill: 'none', stroke: _alpha(threadColor, 0x55), strokeWidth: lineW * 0.8), orbit, 4),
      'name': 'Orbit ring', 'dash': [h * 0.012, h * 0.01],
    });
    cmds.add(_lySep(b, 'sep')); // the big ring is always drawn behind the portraits
  }
  // Threads stop short of the emblem and the portraits as seen on screen.
  final pr = size / 2, er = cSize / 2;
  final r0 = math.min(radius * 0.6, er * 1.06 / cosT);
  final r1 = math.max(r0 + 4, radius - pr * 1.08 / cosT);
  for (int i = 0; i < n; i++) {
    final it = items[i];
    final a = (a0 + i * 360.0 / n) * math.pi / 180;
    final ca = math.cos(a), sa = math.sin(a);
    final ti = b.start + 0.35 + i * 0.12;
    final arm = b.id('arm$i'), face = b.id('face$i');
    if (b.flag('threads', true)) {
      final thr = b.id('thread$i');
      cmds.add({
        ...b.path('thread$i', [
          [r0 * ca, r0 * sa],
          [r1 * ca, r1 * sa],
        ], stroke: _alpha(threadColor, 0xCC), width: lineW, parent: orbit),
        'is3d': true, 'position': [(r0 + r1) / 2 * ca, (r0 + r1) / 2 * sa, 3.0],
      });
      cmds.add(_lyKf(thr, 'trim', ti, [0, 0], 'ease_out'));
      cmds.add(_lyKf(thr, 'trim', ti + 0.45, [0, 100]));
    }
    // arm: undoes the orbit's turn; face: undoes the plane's tilt → upright portrait.
    cmds.addAll(_lyNul3(b, 'arm$i', [radius * ca, radius * sa, 0], parent: orbit, name: 'Arm ${i + 1}'));
    cmds.add(_lyKf(arm, 'rotation', b.start, [0, 0, 0], 'linear'));
    cmds.add(_lyKf(arm, 'rotation', b.end, [0, 0, -sweep]));
    cmds.addAll(_lyNul3(b, 'face$i', [0, 0, 0], parent: arm, name: 'Portrait ${i + 1}'));
    cmds.add(b.setp(face, 'rotation', [tilt, 0, 0]));
    cmds.add(put(b.shape('f${i}_ring', 'ellipse', size * 1.09, size * 1.09, 0, 0, fill: accent), face, 0));
    cmds.add(b.fx(b.id('f${i}_ring'), 'shadow', {'distance': 10, 'angle': 110, 'blur': 18, 'opacity': 55}));
    cmds.addAll(_lyPhoto(b, 'f${i}_img', it.media, 0, 0, size, size, parent: face, is3d: true, z: -0.6, ellipse: true));
    if (it.label.isNotEmpty) {
      final fs = size * 0.14;
      final cw = math.max(size * 0.7, it.label.length * fs * 0.62 + fs * 1.4);
      final ly = pr + fs * 1.1;
      cmds.add(put(b.shape('f${i}_chip', 'rect', cw, fs * 1.8, 0, ly, fill: '#141518', stroke: accent, strokeWidth: fs * 0.1, corner: fs * 0.9), face, -1.2));
      cmds.add(put(b.text('f${i}_label', it.label.toUpperCase(), cw, fs * 1.8, 0, ly, fs, color: '#FFFFFF', weight: 800), face, -1.8));
    }
    cmds.addAll(_dhPop(b, face, ti + 0.3, over: 112, dur: 0.34));
  }
  // Emblem: a disc with the logo / photo (or a short text) in the middle.
  cmds.addAll(_lyNul3(b, 'hub', [0, 0, 0], name: 'Emblem'));
  cmds.add(put(b.shape('hub_disc', 'ellipse', cSize * 1.1, cSize * 1.1, 0, 0, fill: '#0E0F12', stroke: accent, strokeWidth: cSize * 0.035), hub, 0));
  cmds.add(b.fx(b.id('hub_disc'), 'shadow', {'distance': 12, 'angle': 110, 'blur': 24, 'opacity': 60}));
  final cm = b.mediaOf(p, 'center');
  final ct = b.str('center_text', '');
  if (cm != null && b.str('center_fit', 'cover') == 'contain') {
    final k = math.min(cSize * 0.72 / math.max(1.0, cm.width), cSize * 0.72 / math.max(1.0, cm.height));
    cmds.add({...b.media('hub_img', cm, 0, 0, widthPx: cm.width * k, parent: hub), 'is3d': true, 'position': [0, 0, -0.6]});
  } else if (cm != null) {
    cmds.addAll(_lyPhoto(b, 'hub_img', cm, 0, 0, cSize, cSize, parent: hub, is3d: true, z: -0.6, ellipse: true));
  } else if (ct.isNotEmpty) {
    final fs = math.min(cSize * 0.3, cSize * 0.86 / (ct.length * 0.62));
    cmds.add(put(b.text('hub_text', ct.toUpperCase(), cSize, fs * 1.4, 0, 0, fs, color: accent, weight: 900), hub, -0.6));
  }
  final cl = b.str('center_label', '');
  if (cl.isNotEmpty) {
    final fs = cSize * 0.11;
    cmds.add(put(b.text('hub_label', cl.toUpperCase(), cSize * 2.2, fs * 1.5, 0, er * 1.1 + fs * 1.3, fs, color: '#FFFFFF', weight: 800), hub, -1.2));
  }
  cmds.addAll(_dhPop(b, hub, b.start + 0.05, over: 110, dur: 0.4));
  cmds.addAll(_lyFade(b, cmds, fadeIn: false));
  return cmds;
}

// ------------------------------------------------------------ big_canvas

/// "Large canvas": the items are laid out on a board far larger than the
/// frame (row, grid or free positions) inside a precomp with its own 3D
/// camera; the camera travels item to item (eased, the aim leading the body)
/// with a slight swivel / tilt and a slow push while it reads each one.
/// Adds comp `<id>_canvas` and one comp layer `<id>_layer`.
List<Map<String, dynamic>> _bigCanvas(_B b0, Project p) {
  final items = _lyItems(b0, p, fallback: 5, max: 24);
  final n = items.length;
  final b = _lyWithDur(b0, math.max(4.0, n * b0.n('dwell', 2.2)));
  final w = b.w, h = b.h, du = b.dur;
  final comp = b.id('canvas');
  // Builder for the inside of the precomp: its time starts at 0.
  final bb = _B(w, h, {...b.c, 'start': 0.0, 'duration': du}, 0, b.root);
  final zoom = w * 1.38889; // the comp's default camera zoom (defaultZoomFor)
  final plain = b.str('style', 'photo') == 'plain';
  final accent = b.str('color', '#C62828');
  final free = items.any((it) => it.spec['x'] is num && it.spec['y'] is num);
  final layout = b.str('layout', free ? 'free' : (n <= 3 ? 'row' : 'grid'));
  final cols = layout == 'row' ? n : b.n('cols', math.sqrt(n).ceil()).round().clamp(1, n).toInt();
  final baseW = b.f('item_width', w * 0.5, w);
  final gapX = w * 0.24, gapY = h * 0.2;
  final rnd = math.Random(_evSeed(b.id('canvas')));
  final jitter = b.n('jitter', 2.5);

  // Board layout (precomp px, z = 0). cw/ch: outer size of each item.
  final cx = <double>[], cy = <double>[], iw = <double>[], ih = <double>[], cw = <double>[], ch = <double>[];
  for (int i = 0; i < n; i++) {
    final it = items[i];
    final m = it.media;
    final aspect = (m == null ? 0.62 : m.height / math.max(1.0, m.width)).clamp(0.3, 2.2).toDouble();
    final sv = it.spec['w'];
    final pw = sv is num ? (sv <= 3 ? sv.toDouble() * w : sv.toDouble()) : (aspect > 1.05 ? baseW * 0.62 : baseW);
    iw.add(pw);
    ih.add(pw * aspect);
    final size = plain ? [pw, pw * aspect] : _lyCardSize(it, pw, pw * aspect);
    cw.add(size[0]);
    ch.add(size[1]);
    final sx = it.spec['x'], sy = it.spec['y'];
    if (layout == 'free' && sx is num && sy is num) {
      cx.add(sx.toDouble() * w);
      cy.add(sy.toDouble() * h);
    } else {
      // Serpentine rows: the camera never jumps back across the board.
      final r = i ~/ cols, q = i % cols;
      final qq = r.isOdd ? cols - 1 - q : q;
      cx.add(qq * (baseW + gapX));
      cy.add(r * (baseW * 0.62 + gapY) + (qq.isEven ? -1 : 1) * h * (layout == 'row' ? 0.05 : 0.03));
    }
  }
  double minX = double.infinity, minY = double.infinity, maxX = -double.infinity, maxY = -double.infinity;
  for (int i = 0; i < n; i++) {
    minX = math.min(minX, cx[i] - cw[i] / 2);
    maxX = math.max(maxX, cx[i] + cw[i] / 2);
    minY = math.min(minY, cy[i] - ch[i] / 2);
    maxY = math.max(maxY, cy[i] + ch[i] / 2);
  }

  final bg = b.c['bg'] is String ? '${b.c['bg']}' : '#141311';
  final cmds = <Map<String, dynamic>>[
    {'op': 'add_comp', 'id': comp, 'name': 'Big Canvas', 'width': w, 'height': h, 'duration': du, 'background': bg},
    {'op': 'set_camera_mode', 'in_comp': comp, 'mode': '3d'},
    {'op': 'set_comp', 'in_comp': comp, 'motion_blur': b.flag('motion_blur', true)},
  ];
  final inner = <Map<String, dynamic>>[];
  final board = bb.id('board');
  inner.addAll(_lyNul3(bb, 'board', [0, 0, 0], name: 'Board', root: true));
  final tex = b.mediaOf(p, 'board');
  if (tex != null) {
    final k = _lyCover(tex, maxX - minX + w * 2.4, maxY - minY + h * 2.4);
    inner.add({
      ...bb.media('tex', tex, (minX + maxX) / 2, (minY + maxY) / 2, widthPx: tex.width * k, parent: board),
      'name': 'Board texture', 'is3d': true, 'position': [(minX + maxX) / 2, (minY + maxY) / 2, 90.0],
    });
    inner.add(bb.fx(bb.id('tex'), 'color', {'brightness': -18, 'saturation': -12}));
    inner.add(_lySep(bb, 'sep0')); // the board is always drawn behind everything on it
  }
  if (b.flag('connect', false)) {
    for (int i = 1; i < n; i++) {
      inner.add({
        ...bb.path('link$i', [
          [cx[i - 1], cy[i - 1]],
          [cx[i], cy[i]],
        ], stroke: _alpha(b.str('line_color', '#F2EEE4'), 0x66), width: math.max(2.0, w * 0.0016), dash: [w * 0.008, w * 0.006], parent: board),
        'is3d': true, 'position': [(cx[i - 1] + cx[i]) / 2, (cy[i - 1] + cy[i]) / 2, 30.0],
      });
    }
    inner.add(_lySep(bb, 'sep1')); // links under the items
  }
  for (int i = 0; i < n; i++) {
    final it = items[i];
    final cid = bb.id('c$i');
    // Each item 4 px nearer than the one before: overlapping items stack in order.
    inner.addAll(_lyNul3(bb, 'c$i', [cx[i], cy[i], -4.0 * i], parent: board, name: 'Item ${i + 1}'));
    inner.add(bb.setp(cid, 'rotation', [0, 0, (rnd.nextDouble() - 0.5) * 2 * jitter]));
    if (plain) {
      inner.addAll(_lyPhoto(bb, 'c${i}_photo', it.media, 0, 0, iw[i], ih[i], parent: cid, is3d: true));
    } else {
      inner.addAll(_lyCard(bb, 'c$i', it, iw[i], ih[i], parent: cid, is3d: true, accent: accent));
    }
  }
  inner.add({
    'op': 'add_layer', 'type': 'solid', 'id': bb.id('grade'), 'name': 'Grade', 'adjustment': true, 'color': '#00000000',
    'start': 0, 'duration': du,
  });
  inner.add(bb.fx(bb.id('grade'), 'vignette', {'amount': b.n('vignette', 45).clamp(0.0, 100.0).toDouble(), 'size': 50}));
  inner.add(bb.fx(bb.id('grade'), 'grain', {'amount': b.n('grain', 12).clamp(0.0, 100.0).toDouble(), 'size': 2}));

  // Camera stops: [x, y, distance, time weight, yaw°, pitch°, roll°].
  final fill = b.n('fill', 0.62).clamp(0.2, 0.95).toDouble();
  final swivel = b.n('swivel', 7), tilt = b.n('tilt', 4), roll = b.n('roll', 1.2);
  final ov = b.str('overview', 'none');
  final whole = <double>[
    (minX + maxX) / 2, (minY + maxY) / 2,
    math.max((maxX - minX) * zoom / (0.9 * w), (maxY - minY) * zoom / (0.9 * h)), 0.55, 0, 0, 0,
  ];
  final stops = <List<double>>[
    if (ov == 'start' || ov == 'both') whole,
    for (int i = 0; i < n; i++)
      [
        cx[i], cy[i], math.max(cw[i] * zoom / (fill * w), ch[i] * zoom / (fill * h)), 1,
        swivel * (i.isEven ? 1 : -1), tilt * ((i % 3) - 1), roll * (i.isEven ? -1 : 1),
      ],
    if (ov == 'end' || ov == 'both') whole,
  ];
  Map<String, dynamic> cam(String prop, double t, dynamic v, dynamic ease) =>
      {'op': 'set_keyframe', 'target': 'camera', 'prop': prop, 'time': t, 'value': v, 'ease': ease};
  final unit = du / stops.fold<double>(0, (s, e) => s + e[3]);
  var t = 0.0;
  for (int k = 0; k < stops.length; k++) {
    final s = stops[k];
    final last = k == stops.length - 1;
    final span = s[3] * unit;
    final mv = last ? 0.0 : math.min(1.2, span * 0.45);
    final ta = t, tl = last ? du : t + span - mv;
    // The body trails the aim a little: the camera turns towards the next item, then travels.
    final lag = k == 0 ? 0.0 : math.min(0.16, span * 0.08);
    List<double> eye(double yaw, double pitch, double dist) {
      final yr = yaw * math.pi / 180, pr = pitch * math.pi / 180;
      return [s[0] + dist * math.sin(yr) * math.cos(pr), s[1] + dist * math.sin(pr), -dist * math.cos(yr) * math.cos(pr)];
    }

    // While it reads an item the camera keeps pushing in and straightening.
    inner.add(cam('position', ta + lag, eye(s[4], s[5], s[2] * 1.05), 'linear'));
    inner.add(cam('position', last ? du : tl + lag * 0.5, eye(s[4] * 0.35, s[5] * 0.35, s[2] * 0.97), _lyInOut));
    inner.add(cam('poi', ta, [s[0], s[1], 0.0], 'linear'));
    inner.add(cam('poi', tl, [s[0], s[1] - h * 0.004, 0.0], _lyInOut));
    inner.add(cam('roll', ta + lag, s[6], 'linear'));
    inner.add(cam('roll', last ? du : tl + lag * 0.5, s[6] * 0.3, _lyInOut));
    t += span;
  }
  for (final c in inner) {
    cmds.add({'in_comp': comp, ...c});
  }
  final lid = b.id('layer');
  cmds.add({'op': 'add_layer', 'type': 'comp', 'comp': comp, 'id': lid, 'name': 'Big Canvas', 'start': b.start, 'duration': du});
  final en = b.c['enter'], ex = b.c['exit'];
  if (en is String && en != 'none') cmds.add({'op': 'animate_in', 'layer': lid, 'preset': en, 'duration': 0.5});
  if (ex is String && ex != 'none') cmds.add({'op': 'animate_out', 'layer': lid, 'preset': ex, 'duration': 0.4});
  return cmds;
}
// <<< v4-layout
