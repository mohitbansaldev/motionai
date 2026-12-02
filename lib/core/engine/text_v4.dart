import 'dart:math' as math;

import '../model/text_range.dart';
import 'text_clusters.dart';
import 'text_v3.dart';

/// v4-text: timing maths of the named text animators `outline_fill`,
/// `neon_on`, `glass_word`, `type_cursor` and `blur_in_words` (pure Dart,
/// drawn by lib/ui/preview/fx/text_fx_v4.dart).
///
/// [local] is seconds since the layer start, [duration] the layer's
/// `anim_duration`. Curves overlap and are eased; only the neon flicker is
/// stepped on purpose (a tube striking).
class TextV4 {
  TextV4._();

  /// Every animator this file times.
  static const animators = {'outline_fill', 'neon_on', 'glass_word', 'type_cursor', 'blur_in_words'};

  /// Animators with a look of their own (kept after the intro has ended).
  static const looks = {'outline_fill', 'neon_on', 'glass_word', 'type_cursor'};

  static double _d(double duration) => math.max(0.05, duration);

  // ------------------------------------------------------------ outline_fill

  /// Opacity 0..1 of the outline of letter [i] of [n]: the outlines come on
  /// left to right over the first half of the animation.
  static double outlineLevel(int i, int n, double local, double duration) {
    final d = _d(duration);
    final t0 = TextV3.spread(i, n, d * 0.3);
    return TextV3.easeOutCubic((local - t0) / (d * 0.22));
  }

  /// 0..1: how far the fill has wiped across the text (starts while the last
  /// outlines are still coming on).
  static double fillWipe(double local, double duration) {
    final d = _d(duration);
    return TextV3.easeInOut((local - d * 0.3) / (d * 0.7));
  }

  // ----------------------------------------------------------------- neon_on

  /// (progress, brightness) steps of a tube striking.
  static const _neon = [
    (0.0, 0.0), (0.06, 0.85), (0.10, 0.1), (0.18, 0.0), (0.26, 1.0), (0.31, 0.2), (0.40, 0.12),
    (0.47, 1.0), (0.55, 0.45), (0.62, 1.0), (0.70, 0.7), (0.78, 1.0), (0.86, 0.85), (0.92, 1.0),
  ];

  /// How much later (in durations) the slowest word strikes.
  static const neonLagSpan = 0.18;

  /// 0..1 lag of word [word] (stable per layer [seed]); the first word has none.
  static double neonLag(int word, int seed) {
    if (word <= 0) return 0;
    var h = (seed ^ (word * 0x9E3779B1)) & 0x7FFFFFFF;
    h = (h * 1103515245 + 12345) & 0x7FFFFFFF;
    return ((h >> 8) % 1000) / 999.0;
  }

  /// Brightness 0..1 of a tube whose strike is delayed by [lag] (0..1).
  static double neonLevel(double local, double duration, [double lag = 0]) {
    final d = _d(duration);
    final p = (local - lag * neonLagSpan * d) / d;
    if (p >= 1) return 1;
    if (p < 0) return 0;
    var level = 0.0;
    for (final (at, v) in _neon) {
      if (at > p) break;
      level = v;
    }
    return level;
  }

  // -------------------------------------------------------------- glass_word

  /// 0..1 entry of the glass letters (fade + settle).
  static double glassIn(double local, double duration) => TextV3.easeOutCubic(local / (_d(duration) * 0.4));

  /// 0..1 position of the highlight band across the letters, or -1 when no
  /// band is on the text (before it enters and after it has left).
  static double glassSweep(double local, double duration) {
    final d = _d(duration);
    final q = (local - d * 0.15) / (d * 0.85);
    if (q <= 0 || q >= 1) return -1;
    return TextV3.easeInOut(q);
  }

  // ------------------------------------------------------------- type_cursor

  /// One blink of the cursor (s) and the part of it the block is lit.
  static const cursorPeriod = 0.9;
  static const cursorLit = 0.55;

  /// Letters typed so far (same pace as the plain typewriter).
  static int typedCount(int n, double local, double duration) {
    if (n <= 0) return 0;
    final p = duration <= 0 ? 1.0 : (local / duration).clamp(0.0, 1.0).toDouble();
    return (n * p).round().clamp(0, n).toInt();
  }

  /// The cursor block is solid while typing and blinks afterwards.
  static bool cursorOn(double local, double duration) {
    if (local < 0) return false;
    if (local < duration) return true;
    return (local - duration) % cursorPeriod < cursorPeriod * cursorLit;
  }

  // ----------------------------------------------------------- blur_in_words

  /// The range animator `blur_in_words` plays: each word comes out of a blur
  /// with a small rise, the words overlapping across [duration].
  static TextRangeAnimator blurInWords(int words, double duration, double fontSize) {
    final d = _d(duration);
    final span = math.max(0.12, d * 0.45);
    final stagger = words <= 1 ? 0.0 : math.max(0.0, d - span) / (words - 1);
    return TextRangeAnimator(
      id: 'blur_in_words',
      by: 'word',
      duration: span,
      stagger: stagger,
      ease: 'ease_out',
      opacity: 0,
      dy: fontSize * 0.16,
      scale: 104,
      blur: (fontSize * 0.14).clamp(4.0, 24.0).toDouble(),
    );
  }

  // ------------------------------------------------------------------ shared

  /// Time after which a look animator no longer changes the picture
  /// (`type_cursor` keeps blinking: see [cursorOn]).
  static double settleTime(String animator, double duration) {
    final d = _d(duration);
    switch (animator) {
      case 'neon_on':
        return d * (1 + neonLagSpan) + 0.02;
      default:
        return d + 0.02;
    }
  }

  /// Units of [text] a range animator `by` char / word / line works on.
  /// Letters are whole clusters (Devanagari conjuncts stay together) and
  /// spaces do not count; lines are the typed lines (the renderer also
  /// splits at wraps).
  static int unitCount(String text, String by) {
    switch (by) {
      case 'word':
        return TextV3.wordRanges(text).length;
      case 'line':
        return text.split('\n').where((l) => l.trim().isNotEmpty).length;
      default:
        var n = 0;
        for (final (a, b) in TextClusters.ranges(text)) {
          if (text.substring(a, b).trim().isNotEmpty) n++;
        }
        return n;
    }
  }
}
