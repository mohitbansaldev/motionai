import 'anim_prop.dart';

/// v4-anim: one property modifier ("expression" without a script engine).
///
///   time   {rate, delay}                      re-times the property's own keyframes
///   loop   {mode: cycle|pingpong|offset|continue, direction: out|in|both}
///   link   {layer, prop, scale, offset, delay, add}   follow another property
///   wiggle {freq, amp, seed, octaves}         deterministic noise on top
///
/// A property holds at most one modifier of each type. They always run in
/// this order: time → loop → (keyframes) → link → wiggle.
class PropModifier {
  static const types = ['time', 'loop', 'link', 'wiggle'];
  static const loopModes = ['cycle', 'pingpong', 'offset', 'continue'];
  static const loopDirections = ['out', 'in', 'both'];

  final String type;

  // wiggle
  double freq; // changes per second
  List<double> amp; // per dimension (last value repeats), in the property's units
  int seed;
  int octaves;

  // loop
  String mode;
  String direction;

  // time
  double rate;

  // link (and time: [delay])
  String linkLayer; // layer id or "camera"
  String linkProp;
  int linkComponent; // -1 = matching components, else 0..2 of the source drives every dimension
  double scale;
  List<double> offset;
  double delay; // seconds
  bool add; // true = added to the property's own value instead of replacing it

  /// The linked property, resolved by `AnimLinks.bind` (not saved).
  AnimProp? source;

  PropModifier(
    this.type, {
    this.freq = 1,
    List<double>? amp,
    this.seed = 0,
    this.octaves = 1,
    this.mode = 'cycle',
    this.direction = 'out',
    this.rate = 1,
    this.linkLayer = '',
    this.linkProp = '',
    this.linkComponent = -1,
    this.scale = 1,
    List<double>? offset,
    this.delay = 0,
    this.add = false,
  })  : amp = amp ?? <double>[10.0],
        offset = offset ?? <double>[0.0] {
    if (type == 'link') PropModifiers.linksInUse = true;
  }

  PropModifier copy() => PropModifier(
        type,
        freq: freq,
        amp: List.of(amp),
        seed: seed,
        octaves: octaves,
        mode: mode,
        direction: direction,
        rate: rate,
        linkLayer: linkLayer,
        linkProp: linkProp,
        linkComponent: linkComponent,
        scale: scale,
        offset: List.of(offset),
        delay: delay,
        add: add,
      );

  Map<String, dynamic> toJson() {
    switch (type) {
      case 'wiggle':
        return {'type': type, 'freq': freq, 'amp': amp, 'seed': seed, 'octaves': octaves};
      case 'loop':
        return {'type': type, 'mode': mode, 'direction': direction};
      case 'time':
        return {'type': type, 'rate': rate, 'delay': delay};
      case 'link':
        return {
          'type': type,
          'layer': linkLayer,
          'prop': linkProp,
          if (linkComponent >= 0) 'component': linkComponent,
          'scale': scale,
          'offset': offset,
          'delay': delay,
          if (add) 'add': true,
        };
      default:
        return {'type': type};
    }
  }

  /// Null for an unknown type (a project saved by a newer build).
  static PropModifier? fromJson(Map<String, dynamic> j) {
    final type = j['type'];
    if (type is! String || !types.contains(type)) return null;
    double n(String k, double d) => j[k] is num ? (j[k] as num).toDouble() : d;
    List<double>? list(String k) {
      final v = j[k];
      if (v is num) return [v.toDouble()];
      if (v is List && v.isNotEmpty && v.every((e) => e is num)) return [for (final e in v) (e as num).toDouble()];
      return null;
    }

    final mode = j['mode'] is String && loopModes.contains(j['mode']) ? j['mode'] as String : 'cycle';
    final direction = j['direction'] is String && loopDirections.contains(j['direction']) ? j['direction'] as String : 'out';
    final comp = j['component'] is num ? (j['component'] as num).toInt() : -1;
    return PropModifier(
      type,
      freq: n('freq', 1),
      amp: list('amp'),
      seed: j['seed'] is num ? (j['seed'] as num).toInt() : 0,
      octaves: j['octaves'] is num ? (j['octaves'] as num).toInt() : 1,
      mode: mode,
      direction: direction,
      rate: n('rate', 1),
      linkLayer: j['layer'] is String ? j['layer'] as String : '',
      linkProp: j['prop'] is String ? j['prop'] as String : '',
      linkComponent: comp < 0 || comp > 2 ? -1 : comp,
      scale: n('scale', 1),
      offset: list('offset'),
      delay: n('delay', 0),
      add: j['add'] == true,
    );
  }
}

/// v4-anim: evaluates the modifiers of an [AnimProp]. Pure functions of
/// (property, time): preview and export always agree.
class PropModifiers {
  /// True once any link modifier exists in this run; the evaluator only
  /// re-binds link sources when it is set.
  static bool linksInUse = false;

  static int _depth = 0;

  /// Value of [p] at [t] with [mods] applied (see [PropModifier] for the order).
  static List<double> apply(AnimProp p, List<PropModifier> mods, double t) {
    PropModifier? time, loop, link, wiggle;
    for (final m in mods) {
      if (m.type == 'time') {
        time = m;
      } else if (m.type == 'loop') {
        loop = m;
      } else if (m.type == 'link') {
        link = m;
      } else if (m.type == 'wiggle') {
        wiggle = m;
      }
    }
    var tt = t;
    if (time != null) {
      final origin = p.keyframes.isEmpty ? 0.0 : p.keyframes.first.time;
      tt = origin + (t - origin - time.delay) * time.rate;
    }
    var v = loop != null ? _looped(p, loop, tt) : p.baseValueAt(tt);
    if (link != null) v = _linked(p, link, v, t);
    if (wiggle != null) _wiggle(wiggle, v, t);
    return v;
  }

  static List<double> _looped(AnimProp p, PropModifier m, double t) {
    final ks = p.keyframes;
    if (ks.length < 2) return p.baseValueAt(t);
    final t0 = ks.first.time, t1 = ks.last.time;
    final span = t1 - t0;
    if (span <= kTimeEpsilon) return p.baseValueAt(t);
    final after = t > t1 && m.direction != 'in';
    final before = t < t0 && m.direction != 'out';
    if (!after && !before) return p.baseValueAt(t);
    if (m.mode == 'continue') {
      // Keeps the speed the property has at its last (first) keyframe.
      const h = 1.0 / 240.0;
      final edge = after ? t1 : t0;
      final a = p.baseValueAt(edge);
      final b = p.baseValueAt(after ? t1 - h : t0 + h);
      final dt = t - edge;
      return List.generate(p.dims, (i) => a[i] + (after ? a[i] - b[i] : b[i] - a[i]) / h * dt);
    }
    final rel = (t - t0) / span;
    final n = rel.floorToDouble();
    final frac = rel - n;
    if (m.mode == 'pingpong') {
      final odd = n.toInt().isOdd;
      return p.baseValueAt(t0 + (odd ? 1 - frac : frac) * span);
    }
    final v = p.baseValueAt(t0 + frac * span);
    if (m.mode == 'offset') {
      final a = ks.first.value, b = ks.last.value;
      for (int i = 0; i < v.length && i < a.length && i < b.length; i++) {
        v[i] += (b[i] - a[i]) * n;
      }
    }
    return v;
  }

  static List<double> _linked(AnimProp p, PropModifier m, List<double> own, double t) {
    final src = m.source;
    // Unbound, self-linked or a loop of links: the property keeps its own value.
    if (src == null || identical(src, p) || _depth >= 8) return own;
    List<double> s = const <double>[];
    _depth++;
    try {
      s = src.valueAt(t - m.delay);
    } finally {
      _depth--;
    }
    if (s.isEmpty) return own;
    final c = m.linkComponent;
    return List.generate(p.dims, (i) {
      final si = c >= 0 && c < s.length ? c : (i < s.length ? i : s.length - 1);
      final off = m.offset.isEmpty ? 0.0 : m.offset[i < m.offset.length ? i : m.offset.length - 1];
      return (m.add ? own[i] : 0.0) + s[si] * m.scale + off;
    });
  }

  static void _wiggle(PropModifier m, List<double> v, double t) {
    if (m.amp.isEmpty) return;
    final oct = m.octaves < 1 ? 1 : (m.octaves > 6 ? 6 : m.octaves);
    for (int i = 0; i < v.length; i++) {
      final a = m.amp[i < m.amp.length ? i : m.amp.length - 1];
      if (a == 0) continue;
      v[i] += a * noise(t * m.freq, m.seed * 131 + i * 17, oct);
    }
  }

  /// Smooth deterministic noise in about −1..1 (a spline through hashed
  /// values, one per unit of [x]); [octaves] adds finer detail.
  static double noise(double x, int seed, [int octaves = 1]) {
    if (!x.isFinite) return 0;
    double sum = 0, norm = 0, gain = 1, f = 1;
    for (int o = 0; o < octaves; o++) {
      sum += gain * _spline(x * f, seed + o * 1013);
      norm += gain;
      gain *= 0.5;
      f *= 2;
    }
    return norm == 0 ? 0 : sum / norm;
  }

  /// Catmull-Rom through the hashed lattice values: no flat spots at the
  /// lattice points (value noise with smoothstep stalls there).
  static double _spline(double x, int seed) {
    final xf = x.floorToDouble();
    final i = xf.toInt();
    final u = x - xf;
    final p0 = _hash(i - 1, seed), p1 = _hash(i, seed), p2 = _hash(i + 1, seed), p3 = _hash(i + 2, seed);
    return 0.5 *
        (2 * p1 +
            (p2 - p0) * u +
            (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u +
            (3 * p1 - p0 - 3 * p2 + p3) * u * u * u);
  }

  /// Integer hash → −1..1. Stays inside 31 bits so every platform agrees.
  static double _hash(int i, int seed) {
    var h = ((i & 0xffff) * 40503 + ((i >> 16) & 0x7fff) * 30011 + (seed & 0xffff) * 25717 + ((seed >> 16) & 0x7fff) * 9973 + 7919) & 0x7fffffff;
    h = (((h ^ (h >> 13)) & 0xffff) * 60493 + (h >> 16) * 31) & 0x7fffffff;
    h = h ^ (h >> 11);
    return (h & 0xffff) / 32767.5 - 1.0;
  }
}
