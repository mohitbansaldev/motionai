import 'package:flutter/material.dart';

import '../../core/model/layer.dart';
import '../theme.dart';

/// v4-ui: MotionAI design tokens ("Obsidian & Champagne").
///
/// Colours live in [MA] (lib/ui/theme.dart) so every existing screen keeps
/// reading them. This file adds the scales that sit on top of the colours:
/// elevation, type, spacing, radius, shadow and motion. See
/// docs/v4/ui_design.md for the visual direction.

/// Obsidian surfaces: one canvas plus four elevation steps. Higher steps are
/// lighter and are used for things that sit closer to the user.
class MElevation {
  /// The app canvas (behind every panel).
  static const Color canvas = MA.bg;

  /// Step 1: panels and bars.
  static const Color e1 = MA.surface;

  /// Step 2: cards, fields and menus inside a panel.
  static const Color e2 = MA.surface2;

  /// Step 3: hovered / selected rows, raised controls.
  static const Color e3 = MA.surface3;

  /// Step 4: floating things (tooltips, toasts, the command palette).
  static const Color e4 = MA.surface4;

  static const List<Color> steps = [e1, e2, e3, e4];

  /// Surface colour for elevation [level] (0 = canvas, 1..4 = steps).
  static Color level(int level) {
    if (level <= 0) return canvas;
    return steps[(level > 4 ? 4 : level) - 1];
  }
}

/// Spacing scale (logical px). Layouts use these instead of loose numbers.
class MSpace {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Corner radius scale.
class MRadius {
  static const double xs = 4;
  static const double sm = 6;
  static const double md = 10;
  static const double lg = 14;
  static const double xl = 18;
  static const double pill = 999;
}

/// Shadow recipes. Dark UIs get depth from soft, wide, low-contrast shadows
/// and a hairline border, never from hard drop shadows.
class MShadow {
  static const List<BoxShadow> none = [];
  static const List<BoxShadow> low = [BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 2))];
  static const List<BoxShadow> mid = [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 6))];
  static const List<BoxShadow> high = [
    BoxShadow(color: Color(0x8C000000), blurRadius: 40, offset: Offset(0, 16)),
    BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2)),
  ];

  /// Warm glow under primary (gold) actions.
  static const List<BoxShadow> gold = [BoxShadow(color: Color(0x47E2B65D), blurRadius: 14, offset: Offset(0, 3))];
}

/// Motion: short, decelerating moves. Nothing bounces.
class MMotion {
  static const Duration instant = Duration(milliseconds: 80);
  static const Duration fast = Duration(milliseconds: 130);
  static const Duration base = Duration(milliseconds: 190);
  static const Duration slow = Duration(milliseconds: 300);

  /// Default curve: things arrive quickly and settle.
  static const Curve standard = Curves.easeOutCubic;

  /// For moves that start and end on screen (panel resize, tab slide).
  static const Curve emphasized = Curves.easeInOutCubic;

  /// For things leaving the screen.
  static const Curve exit = Curves.easeInCubic;
}

/// Type scale. Inter everywhere; numbers that change (timecode, values) use
/// tabular figures so they do not jitter.
class MType {
  static const TextStyle display = TextStyle(fontFamily: MA.fontFamily, fontSize: 22, height: 1.2, fontWeight: FontWeight.w700, color: MA.text, letterSpacing: -0.2);
  static const TextStyle title = TextStyle(fontFamily: MA.fontFamily, fontSize: 16, height: 1.25, fontWeight: FontWeight.w700, color: MA.text);
  static const TextStyle heading = TextStyle(fontFamily: MA.fontFamily, fontSize: 13.5, height: 1.3, fontWeight: FontWeight.w700, color: MA.text);
  static const TextStyle body = TextStyle(fontFamily: MA.fontFamily, fontSize: 13, height: 1.4, fontWeight: FontWeight.w400, color: MA.text);
  static const TextStyle bodyDim = TextStyle(fontFamily: MA.fontFamily, fontSize: 13, height: 1.4, fontWeight: FontWeight.w400, color: MA.textDim);
  static const TextStyle label = TextStyle(fontFamily: MA.fontFamily, fontSize: 12, height: 1.3, fontWeight: FontWeight.w600, color: MA.text);
  static const TextStyle caption = TextStyle(fontFamily: MA.fontFamily, fontSize: 11, height: 1.3, fontWeight: FontWeight.w500, color: MA.textDim);

  /// Small caps style panel titles ("LAYERS", "EFFECTS").
  static const TextStyle overline = TextStyle(fontFamily: MA.fontFamily, fontSize: 10.5, height: 1.2, fontWeight: FontWeight.w800, color: MA.textDim, letterSpacing: 1.4);

  /// Timecode and other live numbers.
  static const TextStyle timecode = TextStyle(
    fontFamily: MA.fontFamily,
    fontSize: 13,
    height: 1.2,
    fontWeight: FontWeight.w700,
    color: MA.accentHi,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// Value read-outs next to sliders.
  static const TextStyle value = TextStyle(
    fontFamily: MA.fontFamily,
    fontSize: 12,
    height: 1.2,
    fontWeight: FontWeight.w600,
    color: MA.accent2,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// Keycap text in shortcut hints.
  static const TextStyle key = TextStyle(
    fontFamily: MA.fontFamily,
    fontSize: 10.5,
    height: 1.2,
    fontWeight: FontWeight.w700,
    color: MA.textDim,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

/// Semantic colours for what a thing IS in the timeline.
class MLayer {
  static const Color video = MA.layerVideo;
  static const Color image = MA.layerImage;
  static const Color text = MA.layerText;
  static const Color shape = MA.layerShape;
  static const Color solid = MA.layerSolid;
  static const Color audio = MA.layerAudio;
  static const Color nullObject = MA.layerNull;
  static const Color comp = MA.layerComp;
  static const Color camera = MA.layerCamera;
  static const Color keyframe = MA.keyframe;

  static Color color(LayerType t) => switch (t) {
        LayerType.video => video,
        LayerType.image => image,
        LayerType.text => text,
        LayerType.solid => solid,
        LayerType.nullObject => nullObject,
        LayerType.audio => audio,
        LayerType.shape => shape,
        LayerType.comp => comp,
      };
}

/// "1 m 05 s" / "42 s" / "2 h 03 m" for durations shown to the user.
String mFormatDuration(double seconds) {
  if (seconds.isNaN || seconds.isInfinite || seconds < 0) return '0 s';
  final s = seconds.round();
  if (s < 60) return '$s s';
  if (s < 3600) return '${s ~/ 60} m ${(s % 60).toString().padLeft(2, '0')} s';
  return '${s ~/ 3600} h ${((s % 3600) ~/ 60).toString().padLeft(2, '0')} m';
}
