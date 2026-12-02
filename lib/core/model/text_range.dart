// v4-text: After Effects style range animators for text layers and the
// Indian number formats of counters (pure Dart, no Flutter imports).
import 'dart:math' as math;

import 'easing.dart';

/// What one range animator does to one unit (letter cluster, word or line)
/// at one moment. The resting state is [TextUnitState.rest].
class TextUnitState {
  /// 0..1 multiplier.
  final double opacity;

  /// Offset in layer px.
  final double dx, dy;

  /// 1 = resting size.
  final double scale;

  /// Degrees, clockwise.
  final double rotation;

  /// Blur radius in px.
  final double blur;

  /// 0..1: how far the unit is tinted toward [color] (0 = own colour).
  final double colorMix;

  /// ARGB tint (0 = none).
  final int color;

  const TextUnitState({
    this.opacity = 1,
    this.dx = 0,
    this.dy = 0,
    this.scale = 1,
    this.rotation = 0,
    this.blur = 0,
    this.colorMix = 0,
    this.color = 0,
  });

  static const rest = TextUnitState();

  bool get isRest =>
      opacity >= 0.999 && dx.abs() < 0.01 && dy.abs() < 0.01 && (scale - 1).abs() < 0.0005 && rotation.abs() < 0.01 && blur < 0.05 && colorMix < 0.002;
}

/// One text range animator (AE "text animator"): [props] are applied to the
/// units of the text and released (mode `in`), reached (mode `out`) or pulsed
/// (mode `loop`) unit by unit, [stagger] seconds apart in [order].
///
/// Times are seconds after the layer start, so moving the layer keeps them.
class TextRangeAnimator {
  static const bys = ['char', 'word', 'line'];
  static const orders = ['forward', 'reverse', 'center', 'random'];
  static const modes = ['in', 'out', 'loop'];
  static const propKeys = ['opacity', 'offset', 'scale', 'rotation', 'blur', 'tracking', 'color'];

  String id;
  String by; // char | word | line
  double start; // seconds after the layer start
  double duration; // seconds per unit (loop: one cycle)
  double stagger; // seconds between two units
  String order; // forward | reverse | center | random
  String ease; // Easing name
  String mode; // in | out | loop
  int seed; // order: random

  // The animated state (how a unit looks when the animator is fully applied).
  double opacity; // 0..100 (100 = unchanged)
  double dx, dy; // px
  double scale; // percent (100 = unchanged)
  double rotation; // degrees
  double blur; // px
  double tracking; // px between neighbouring letters
  int color; // ARGB, 0 = unchanged

  TextRangeAnimator({
    this.id = 'ta1',
    this.by = 'char',
    this.start = 0,
    this.duration = 0.5,
    this.stagger = 0.04,
    this.order = 'forward',
    this.ease = 'ease_out',
    this.mode = 'in',
    this.seed = 0,
    this.opacity = 100,
    this.dx = 0,
    this.dy = 0,
    this.scale = 100,
    this.rotation = 0,
    this.blur = 0,
    this.tracking = 0,
    this.color = 0,
  });

  Easing? _easing;
  String? _easingOf;

  /// The parsed [ease] (ease-out when the name is unknown).
  Easing get easing {
    final hit = _easing;
    if (hit != null && _easingOf == ease) return hit;
    Easing e;
    try {
      e = Easing.parse(ease);
    } on FormatException {
      e = Easing.easeOut;
    }
    _easing = e;
    _easingOf = ease;
    return e;
  }

  /// Play position (0 = first) of each of [n] units.
  List<int> ranks(int n) {
    final out = List<int>.filled(n < 0 ? 0 : n, 0);
    if (n <= 1) return out;
    switch (order) {
      case 'reverse':
        for (int i = 0; i < n; i++) {
          out[i] = n - 1 - i;
        }
      case 'center':
        for (int i = 0; i < n; i++) {
          out[i] = (2 * i - (n - 1)).abs() ~/ 2;
        }
      case 'random':
        final idx = [for (int i = 0; i < n; i++) i];
        var s = (seed ^ 0x2545F491) & 0x7FFFFFFF;
        for (int i = n - 1; i >= 1; i--) {
          s = (s * 1103515245 + 12345) & 0x7FFFFFFF;
          final j = (s >> 8) % (i + 1);
          final tmp = idx[i];
          idx[i] = idx[j];
          idx[j] = tmp;
        }
        for (int k = 0; k < n; k++) {
          out[idx[k]] = k;
        }
      default:
        for (int i = 0; i < n; i++) {
          out[i] = i;
        }
    }
    return out;
  }

  /// The largest play position among [n] units.
  int maxRank(int n) {
    if (n <= 1) return 0;
    return order == 'center' ? (n - 1) ~/ 2 : n - 1;
  }

  /// Seconds (after the layer start) at which the last of [n] units is done
  /// (loop: when the last unit starts its first cycle).
  double endTime(int n) => start + maxRank(n) * stagger + (mode == 'loop' ? 0 : duration);

  /// True while the animator changes the picture of a text with [n] units.
  bool activeAt(int n, double local) {
    if (n <= 0) return false;
    if (mode == 'in') return local < endTime(n);
    return local > start;
  }

  /// 0 = the unit rests, 1 = the animator's props are fully applied
  /// (eases with overshoot can leave that range for a moment).
  double amountAt(int rank, double local) {
    final t = local - start - rank * stagger;
    switch (mode) {
      case 'loop':
        if (t <= 0 || duration <= 0) return 0;
        return (1 - math.cos(2 * math.pi * t / duration)) / 2;
      case 'out':
        return _eased(t);
      default:
        return 1 - _eased(t);
    }
  }

  double _eased(double t) {
    if (duration <= 0) return t >= 0 ? 1 : 0;
    final q = (t / duration).clamp(0.0, 1.0).toDouble();
    return easing.transform(q);
  }

  /// The look of a unit at [amount]. [pos]: the unit's place in letter
  /// widths from the centre of the text (drives `tracking`).
  TextUnitState state(double amount, [double pos = 0]) {
    if (amount == 0) return TextUnitState.rest;
    final ac = amount.clamp(0.0, 1.0).toDouble();
    return TextUnitState(
      opacity: (1 + (opacity / 100 - 1) * ac).clamp(0.0, 1.0).toDouble(),
      dx: (dx + tracking * pos) * amount,
      dy: dy * amount,
      scale: math.max(0.0, 1 + (scale / 100 - 1) * amount),
      rotation: rotation * amount,
      blur: math.max(0.0, blur * ac),
      colorMix: color == 0 ? 0.0 : ac,
      color: color,
    );
  }

  int get signature =>
      Object.hash(id, by, start, duration, stagger, order, ease, mode, seed, opacity, dx, dy, scale, rotation, blur, tracking, color);

  TextRangeAnimator copy() => TextRangeAnimator.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'id': id,
        'by': by,
        'start': start,
        'duration': duration,
        'stagger': stagger,
        'order': order,
        'ease': ease,
        'mode': mode,
        if (seed != 0) 'seed': seed,
        'props': {
          if (opacity != 100) 'opacity': opacity,
          if (dx != 0 || dy != 0) 'offset': [dx, dy],
          if (scale != 100) 'scale': scale,
          if (rotation != 0) 'rotation': rotation,
          if (blur != 0) 'blur': blur,
          if (tracking != 0) 'tracking': tracking,
          if (color != 0) 'color': color,
        },
      };

  static TextRangeAnimator fromJson(Map<String, dynamic> j) {
    final p = j['props'] is Map ? Map<String, dynamic>.from(j['props'] as Map) : const <String, dynamic>{};
    final off = p['offset'];
    double at(int i) => off is List && off.length > i && off[i] is num ? (off[i] as num).toDouble() : 0.0;
    return TextRangeAnimator(
      id: j['id'] as String? ?? 'ta1',
      by: j['by'] as String? ?? 'char',
      start: (j['start'] as num? ?? 0).toDouble(),
      duration: (j['duration'] as num? ?? 0.5).toDouble(),
      stagger: (j['stagger'] as num? ?? 0.04).toDouble(),
      order: j['order'] as String? ?? 'forward',
      ease: j['ease'] as String? ?? 'ease_out',
      mode: j['mode'] as String? ?? 'in',
      seed: (j['seed'] as num? ?? 0).toInt(),
      opacity: (p['opacity'] as num? ?? 100).toDouble(),
      dx: at(0),
      dy: at(1),
      scale: (p['scale'] as num? ?? 100).toDouble(),
      rotation: (p['rotation'] as num? ?? 0).toDouble(),
      blur: (p['blur'] as num? ?? 0).toDouble(),
      tracking: (p['tracking'] as num? ?? 0).toDouble(),
      color: (p['color'] as num? ?? 0).toInt(),
    );
  }
}

/// Number formats of counters beyond the default western grouping:
///
///   indian        12,34,567
///   lakh          10 LAKH        (value / 1,00,000)
///   crore         1.2 CRORE      (value / 1,00,00,000)
///   indian_short  picks plain / LAKH / CRORE by size
///
/// `decimals` applies to the number that is shown (so 1.2 CRORE needs 1).
class CounterFormat {
  CounterFormat._();

  static const all = ['indian', 'lakh', 'crore', 'indian_short'];

  static const lakh = 100000.0;
  static const crore = 10000000.0;

  /// Indian digit grouping of an unsigned whole number: 1234567 → 12,34,567.
  static String group(String digits) {
    if (digits.length <= 3) return digits;
    final last3 = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    return '${parts.join(',')},$last3';
  }

  /// [v] with [decimals] places and Indian grouping.
  static String number(double v, int decimals) {
    var str = v.toStringAsFixed(decimals.clamp(0, 8).toInt());
    final neg = str.startsWith('-');
    if (neg) str = str.substring(1);
    final parts = str.split('.');
    return '${neg ? '-' : ''}${group(parts[0])}${parts.length > 1 ? '.${parts[1]}' : ''}';
  }

  static String format(double v, String format, int decimals) {
    switch (format) {
      case 'lakh':
        return '${number(v / lakh, decimals)} LAKH';
      case 'crore':
        return '${number(v / crore, decimals)} CRORE';
      case 'indian_short':
        final a = v.abs();
        if (a >= crore) return '${number(v / crore, decimals)} CRORE';
        if (a >= lakh) return '${number(v / lakh, decimals)} LAKH';
        return number(v, 0);
      default:
        return number(v, decimals);
    }
  }
}
