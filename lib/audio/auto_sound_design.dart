import 'dart:math' as math;

import '../core/engine/precomp.dart';
import '../core/model/anim_prop.dart';
import '../core/model/camera.dart';
import '../core/model/easing.dart';
import '../core/model/layer.dart';
import '../core/model/project.dart';

/// v4-auto: one moment in a composition that deserves a sound.
///
/// [time] and [span] are seconds of the composition that was scanned (events
/// found inside nested comps are mapped up through their comp layers).
class SoundEvent {
  /// Where the sound's peak belongs: the fastest point of a move, the landing
  /// of a slam, the start of a stroke, the flash frame, the counter start.
  final double time;

  /// How long the motion lasts.
  final double span;

  /// One of [AutoSoundDesign.families].
  final String family;

  /// Bigger = more important; the picker keeps the biggest in each window.
  final double importance;

  /// How much of the frame moved (0..1.5); picks soft or heavy sounds.
  final double strength;

  /// Layer id (with the comp-layer path for nested comps) or "camera".
  final String source;

  /// Human-readable reason, for the log.
  final String why;

  const SoundEvent({
    required this.time,
    required this.span,
    required this.family,
    required this.importance,
    required this.strength,
    required this.source,
    required this.why,
  });

  Map<String, dynamic> toJson() => {
        'time': (time * 1000).roundToDouble() / 1000,
        'span': (span * 1000).roundToDouble() / 1000,
        'family': family,
        'importance': (importance * 100).roundToDouble() / 100,
        'source': source,
        'why': why,
      };
}

/// v4-auto: thresholds for one `intensity` of auto_sound_design.
class SoundDesignTuning {
  /// Slowest move that counts (fraction of the frame per second).
  final double minSpeed;

  /// Least important move that gets a sound.
  final double minImportance;

  /// Only the most important movement in any window of this many seconds.
  final double window;

  /// Offset on every level (dB).
  final double levelDb;

  /// Ticks per counter.
  final int ticks;

  /// Rich only: a soft whoosh under paper moves, bright short swishes.
  final bool stack;

  const SoundDesignTuning({
    required this.minSpeed,
    required this.minImportance,
    required this.window,
    required this.levelDb,
    required this.ticks,
    this.stack = false,
  });

  static SoundDesignTuning of(String intensity) => switch (intensity) {
        'subtle' => const SoundDesignTuning(minSpeed: 0.40, minImportance: 0.40, window: 0.8, levelDb: -3, ticks: 3),
        'rich' => const SoundDesignTuning(minSpeed: 0.14, minImportance: 0.08, window: 0.4, levelDb: 2, ticks: 6, stack: true),
        _ => const SoundDesignTuning(minSpeed: 0.22, minImportance: 0.15, window: 0.4, levelDb: 0, ticks: 4),
      };
}

/// v4-auto: finds the real motion in a composition (pure; no project changes).
///
///  * whoosh  — a position / scale / camera keyframe span faster than the threshold
///  * impact  — a fast move that lands and then holds (a slam)
///  * paper   — the same moves on article / page / document layers, and page curls
///  * draw    — draw-on strokes: shape `trim`, ink / wipe `reveal`, text marks, write_on
///  * tick    — number counters
///  * shutter — flash cuts (`flash` effect peaks, "Flash" solids)
class AutoSoundDesign {
  static const families = ['whoosh', 'impact', 'paper', 'draw', 'tick', 'shutter'];
  static const intensities = ['subtle', 'normal', 'rich'];

  /// Loudness targets (approx. LUFS) at intensity "normal". The voice-over
  /// sits at −16, so every sound is 10 dB or more under it; ambience is lowest.
  static const targets = {'whoosh': -31.0, 'impact': -27.0, 'paper': -29.0, 'draw': -30.0, 'tick': -33.0, 'shutter': -29.0, 'ambience': -40.0};

  static final _paperWords = RegExp(r'article|page|paper|report|document|newspaper|clipping|note_card|poster|book|letter|source_card', caseSensitive: false);

  /// Every candidate in [comp] and the comps nested in it, in time order.
  static List<SoundEvent> scan(Project p, Composition comp, {SoundDesignTuning? tuning}) {
    final out = <SoundEvent>[];
    _scan(p, comp, (t) => t, 1.0, double.negativeInfinity, double.infinity, 1.0, '', 0, out, tuning ?? SoundDesignTuning.of('normal'));
    out.sort((a, b) => a.time.compareTo(b.time));
    return out;
  }

  /// Restraint: the most important events, never two within [window] seconds
  /// of each other or of a [taken] time (sounds already on the timeline).
  static List<SoundEvent> pick(List<SoundEvent> events,
      {double window = 0.4, double from = 0, double to = double.infinity, List<double> taken = const []}) {
    final sorted = [...events]..sort((a, b) {
        final c = b.importance.compareTo(a.importance);
        return c != 0 ? c : a.time.compareTo(b.time);
      });
    final kept = <SoundEvent>[];
    for (final e in sorted) {
      if (e.time < from - 1e-6 || e.time > to + 1e-6) continue;
      if (taken.any((t) => (t - e.time).abs() < window)) continue;
      if (kept.any((k) => (k.time - e.time).abs() < window)) continue;
      kept.add(e);
    }
    kept.sort((a, b) => a.time.compareTo(b.time));
    return kept;
  }

  /// Offsets (0..1 of the counter's duration) of [n] ticks that follow the
  /// counter's ease-out: fast at first, slowing into the final number.
  static List<double> tickOffsets(int n) => [
        for (int k = 0; k < n; k++) 1 - math.pow(1 - (k + 0.5) / n, 1 / 3).toDouble(),
      ];

  // ------------------------------------------------------------------ scan

  static void _scan(Project p, Composition comp, double Function(double) map, double rate, double lo, double hi, double weight, String path,
      int depth, List<SoundEvent> out, SoundDesignTuning tune) {
    final diag = math.max(1.0, math.sqrt(comp.width * comp.width + comp.height * comp.height));

    void add(double t, double span, String family, double importance, double strength, String source, String why) {
      if (t < lo - 1e-6 || t > hi + 1e-6) return;
      out.add(SoundEvent(
        time: map(t),
        span: span * rate,
        family: family,
        importance: importance * weight,
        strength: strength * weight,
        source: '$path$source',
        why: why,
      ));
    }

    // Keyframe spans of [prop] that are real moves. [kind]: position | scale.
    void moves(AnimProp? prop, String kind, double w, bool paper, String source, String label, double t0, double t1) {
      if (prop == null) return;
      final ks = prop.keyframes;
      for (int i = 0; i + 1 < ks.length; i++) {
        final a = ks[i], b = ks[i + 1];
        final d = (b.time - a.time) * rate;
        if (d < 0.02 || a.easing.type == EaseType.hold) continue;
        if (b.time < t0 - 1e-6 || a.time > t1 + 1e-6) continue;
        final m = _magnitude(kind, a.value, b.value, diag);
        if (m < (kind == 'position' ? 0.04 : 0.08)) continue;
        final speed = m / d;
        if (speed < tune.minSpeed) continue;
        final importance = w * math.min(1.5, m) * math.sqrt(math.min(3.0, speed));
        if (importance * weight < tune.minImportance) continue;
        final holds = i + 2 >= ks.length || b.easing.type == EaseType.hold || _same(b.value, ks[i + 2].value);
        final landing = a.easing.transform(0.8) <= 0.75; // accelerates into the end
        final slam = holds && m >= 0.1 && ((landing && d <= 0.6) || d <= 0.2);
        final what = '$label ${kind == 'position' ? 'moves ${(m * 100).round()}% of the frame' : 'scales ${(m * 100).round()}%'} in ${d.toStringAsFixed(2)} s';
        final strength = w * math.min(1.5, m);
        if (paper) {
          add(slam ? b.time : a.time + (b.time - a.time) * _halfway(a.easing), d, 'paper', importance + 0.3, strength, source, '$what (paper)');
        } else if (slam) {
          add(b.time, d, 'impact', importance + 1.0, strength, source, '$what and lands (slam)');
        } else {
          add(a.time + (b.time - a.time) * _halfway(a.easing), d, 'whoosh', importance, strength, source, what);
        }
      }
    }

    // Camera moves fill the whole frame.
    final cam = comp.camera;
    const far = double.infinity;
    if (cam.mode == CameraMode.twoD) {
      moves(cam.props[CamProps.pan], 'position', 1.5, false, 'camera', 'camera pan', -far, far);
      moves(cam.props[CamProps.zoom2d], 'scale', 1.5, false, 'camera', 'camera zoom', -far, far);
    } else if (cam.mode == CameraMode.threeD) {
      moves(cam.props[CamProps.position], 'position', 1.5, false, 'camera', 'camera', -far, far);
      moves(cam.props[CamProps.poi], 'position', 1.5, false, 'camera', 'camera target', -far, far);
      moves(cam.props[CamProps.zoom], 'scale', 1.5, false, 'camera', 'camera lens', -far, far);
    }

    for (final l in comp.layers) {
      if (!l.visible || l.type == LayerType.audio) continue;
      final label = '"${l.name}"';
      final paper = _isPaper(comp, l);
      final w = _weight(comp, l);
      bool inLayer(double t) => t >= l.start - 1e-6 && t <= l.end + 1e-6;

      if (!l.adjustment) {
        moves(l.props[Props.position], 'position', w, paper, l.id, label, l.start, l.end);
        moves(l.props[Props.scale], 'scale', w, paper, l.id, label, l.start, l.end);
      }

      // Draw-on strokes: trim on shape layers.
      final trim = l.props[Props.trim];
      if (trim != null) {
        final ks = trim.keyframes;
        for (int i = 0; i + 1 < ks.length; i++) {
          final a = ks[i], b = ks[i + 1];
          if (a.easing.type == EaseType.hold || !inLayer(a.time)) continue;
          var change = 0.0;
          for (int k = 0; k < a.value.length && k < b.value.length; k++) {
            change = math.max(change, (b.value[k] - a.value[k]).abs());
          }
          if (change < 20 || b.time - a.time < 0.02) continue;
          add(a.time, b.time - a.time, 'draw', 1.2, w, l.id, '$label draws on (trim ${change.round()}%)');
        }
      }

      for (final e in l.effects) {
        if (!e.enabled) continue;
        if (e.type == 'reveal' || e.type == 'page_curl') {
          final pr = e.params['progress'];
          if (pr == null) continue;
          final kindValue = e.params['kind']?.staticValue;
          final kind = kindValue == null || kindValue.isEmpty ? 0 : kindValue[0].round();
          final ks = pr.keyframes;
          for (int i = 0; i + 1 < ks.length; i++) {
            final a = ks[i], b = ks[i + 1];
            if (a.easing.type == EaseType.hold || !inLayer(a.time)) continue;
            if ((b.value[0] - a.value[0]).abs() < 40 || b.time - a.time < 0.02) continue;
            final d = b.time - a.time;
            if (e.type == 'page_curl') {
              add(a.time + d * 0.3, d, 'paper', 1.0, w, l.id, '$label page curl');
            } else if (kind == 1 || kind == 3) {
              add(a.time, d, 'draw', 1.2, w, l.id, '$label ${kind == 1 ? 'ink' : 'wipe'} reveal');
            } else {
              add(a.time + d * 0.5, d, 'whoosh', 0.5, w * 0.5, l.id, '$label soft reveal');
            }
          }
        } else if (e.type == 'flash') {
          for (final t in _peaks(e.params['amount'], 30)) {
            if (inLayer(t)) add(t, 0.1, 'shutter', 3.0, 1.0, l.id, '$label flash cut');
          }
        }
      }
      if (l.type == LayerType.solid && l.name.toLowerCase().startsWith('flash')) {
        for (final t in _peaks(l.props[Props.opacity], 60)) {
          if (inLayer(t)) add(t, 0.1, 'shutter', 3.0, 1.0, l.id, '$label flash cut');
        }
      }

      final text = l.text;
      if (text != null) {
        final ctr = text.counter;
        if (ctr != null && ctr.duration > 0.2 && ctr.from != ctr.to && inLayer(ctr.start)) {
          add(ctr.start, ctr.duration, 'tick', 1.0, w, l.id, '$label counts ${ctr.valueAt(ctr.start)} to ${ctr.valueAt(ctr.start + ctr.duration)}');
        }
        for (final m in text.marks) {
          if (m.style == 'color' || !inLayer(m.start)) continue;
          add(m.start, m.duration, 'draw', 1.2, w, l.id, '$label ${m.style} mark on "${m.phrase}"');
        }
        if (text.animator == 'write_on' && text.animDuration > 0) {
          add(l.start, text.animDuration, 'draw', 1.2, w, l.id, '$label writes on');
        }
      }
    }

    // Nested comps, through each comp layer's time mapping.
    if (depth >= 6) return;
    for (final l in comp.layers) {
      if (!l.visible || l.type != LayerType.comp || l.speed <= 0) continue;
      final child = Precomp.childOf(p, l);
      if (child == null) continue;
      final a = math.max(l.start, lo), b = math.min(l.end, hi);
      if (b <= a) continue;
      double up(double ct) => map(l.start + (ct - l.sourceIn) / l.speed);
      _scan(p, child, up, rate / l.speed, l.sourceIn + (a - l.start) * l.speed, math.min(child.duration, l.sourceIn + (b - l.start) * l.speed),
          weight * math.max(0.3, _weight(comp, l)), '$path${l.id}/', depth + 1, out, tune);
    }
  }

  /// How far a keyframe span travels, as a fraction of the frame.
  static double _magnitude(String kind, List<double> a, List<double> b, double diag) {
    final n = math.min(a.length, b.length);
    if (kind == 'position') {
      var s = 0.0;
      for (int i = 0; i < n; i++) {
        s += (b[i] - a[i]) * (b[i] - a[i]);
      }
      return math.sqrt(s) / diag;
    }
    var m = 0.0;
    for (int i = 0; i < n && i < 2; i++) {
      final big = math.max(1.0, math.max(a[i].abs(), b[i].abs()));
      m = math.max(m, (b[i] - a[i]).abs() / big);
    }
    return m;
  }

  static bool _same(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > 1e-3 * math.max(1.0, a[i].abs())) return false;
    }
    return true;
  }

  /// Linear time (0..1) at which the eased move is half done: its fastest region.
  static double _halfway(Easing e) {
    for (int i = 1; i < 10; i++) {
      if (e.transform(i / 10) >= 0.5) return i / 10;
    }
    return 0.5;
  }

  /// Times of the local maxima of a scalar property that reach [min].
  static List<double> _peaks(AnimProp? p, double min) {
    if (p == null) return const [];
    final ks = p.keyframes;
    final out = <double>[];
    for (int i = 0; i < ks.length; i++) {
      final v = ks[i].value[0];
      if (v < min) continue;
      if (i > 0 && ks[i - 1].value[0] >= v) continue;
      if (i + 1 < ks.length && ks[i + 1].value[0] > v) continue;
      out.add(ks[i].time);
    }
    return out;
  }

  /// Share of the frame a layer covers (0.15..1): big things matter more.
  static double _weight(Composition comp, Layer l) {
    if (l.type == LayerType.nullObject) return 0.6; // a group: its children move with it
    if (l.type == LayerType.text) return 0.25;
    final sc = l.prop(Props.scale);
    final s = sc.isAnimated ? sc.keyframes.last.value : sc.staticValue;
    final area = (l.width * s[0].abs() / 100) * (l.height * s[1].abs() / 100);
    final frame = math.max(1.0, comp.width * comp.height);
    return math.sqrt(area / frame).clamp(0.15, 1.0).toDouble();
  }

  /// Article / page / document layers (by id or name, own or a parent's).
  static bool _isPaper(Composition comp, Layer l) {
    Layer? cur = l;
    for (int i = 0; i < 8 && cur != null; i++) {
      if (_paperWords.hasMatch('${cur.id} ${cur.name}')) return true;
      final pid = cur.parentId;
      cur = pid == null || pid == cur.id ? null : comp.layerById(pid);
    }
    return false;
  }
}
