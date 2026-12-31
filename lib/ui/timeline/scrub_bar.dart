import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/model/layer.dart';
import '../../services/taste_marks.dart'; // win-60
import '../../state/editor_controller.dart';
import '../../state/marker_nav.dart';
import '../theme.dart';
import 'timeline_view.dart' show TimelineViewState;

/// win-58: the whole video in one bar. Press or drag to move through it, press
/// a marker's flag to go exactly there. Used on the player, in full screen
/// and (with [timeline]) above the timeline, where it also shows the clips
/// and the part the timeline is zoomed in on.
class ScrubBar extends StatefulWidget {
  final EditorController c;
  final GlobalKey<TimelineViewState>? timeline;
  final double height;

  /// Room left and right, so the knob is never cut off.
  static const double pad = 9;
  const ScrubBar({super.key, required this.c, this.timeline, this.height = 30});

  @override
  State<ScrubBar> createState() => _ScrubBarState();
}

class _ScrubBarState extends State<ScrubBar> {
  double? _hover; // px
  bool _drag = false, _resume = false;
  EditorController get c => widget.c;

  @override
  void initState() {
    super.initState();
    // The timeline is built after this bar: connect once it exists.
    if (widget.timeline != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  double _w = 1;
  double _t(double x) => ((x - ScrubBar.pad) / _w).clamp(0.0, 1.0) * c.comp.duration;
  double _x(double t) => ScrubBar.pad + t / math.max(1e-6, c.comp.duration) * _w;

  /// The time under [x]; near a marker, the marker itself.
  double _snapped(double x) {
    double? best;
    var d = 7.0;
    for (final m in c.compMarkers) {
      final e = (_x(m.time) - x).abs();
      if (e < d) {
        d = e;
        best = m.time;
      }
    }
    return best ?? _t(x);
  }

  void _go(double t) {
    c.seek(t);
    widget.timeline?.currentState?.reveal(t);
  }

  void _start(double x) {
    _resume = c.playing;
    final rate = c.rate;
    if (_resume) c.pause();
    if (_resume && rate < 0) _resume = false; // was shuttling back
    setState(() {
      _drag = true;
      _hover = x;
    });
    _go(_snapped(x));
  }

  void _end() {
    if (!_drag) return;
    setState(() => _drag = false);
    if (_resume) c.play();
    _resume = false;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        _w = math.max(1, box.maxWidth - ScrubBar.pad * 2);
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onHover: (e) => setState(() => _hover = e.localPosition.dx),
          onExit: (_) => setState(() => _hover = null),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _go(_snapped(d.localPosition.dx)),
            onHorizontalDragStart: (d) => _start(d.localPosition.dx),
            onHorizontalDragUpdate: (d) {
              setState(() => _hover = d.localPosition.dx);
              _go(_snapped(d.localPosition.dx));
            },
            onHorizontalDragEnd: (_) => _end(),
            onHorizontalDragCancel: _end,
            child: SizedBox(
              height: widget.height,
              width: double.infinity,
              child: Stack(children: [
                Positioned.fill(
                  child: RepaintBoundary(child: CustomPaint(painter: _ScrubBack(c, widget.timeline != null, Listenable.merge([c, TasteMarks.instance])))),
                ),
                Positioned.fill(
                  child: CustomPaint(
                    painter: _ScrubFront(
                      c,
                      widget.timeline?.currentState,
                      _hover,
                      _drag,
                      Listenable.merge([c.timeNotifier, c, ?widget.timeline?.currentState?.viewChanged]),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        );
      });
}

double _px(EditorController c, Size size, double t) =>
    ScrubBar.pad + (t / math.max(1e-6, c.comp.duration)).clamp(0.0, 1.0) * (size.width - ScrubBar.pad * 2);

void _text(Canvas canvas, String s, Offset at, Color color, {double size = 9.5, double maxW = 80}) {
  if (s.isEmpty || maxW < 14) return;
  final tp = TextPainter(
    text: TextSpan(
        text: s,
        style: TextStyle(fontFamily: MA.fontFamily, fontSize: size, fontWeight: FontWeight.w700, color: color, fontFeatures: const [FontFeature.tabularFigures()])),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: maxW);
  tp.paint(canvas, at);
}

/// "3:12" on the bar.
String shortTime(double t) {
  final s = t.floor();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// What changes only with an edit: parts between markers, clips, names.
class _ScrubBack extends CustomPainter {
  final EditorController c;
  final bool clips;
  _ScrubBack(this.c, this.clips, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final ms = c.compMarkers;
    final line = size.height - 8;
    if (clips) {
      canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0B0D10));
      final pic = Paint()..color = const Color(0xFF39424F), snd = Paint()..color = const Color(0xFF2C4A3E);
      for (final l in c.comp.layers) {
        if (!l.visible) continue;
        final a = _px(c, size, l.start), b = math.max(a + 1, _px(c, size, l.end) - 1);
        final audio = l.type == LayerType.audio;
        canvas.drawRect(Rect.fromLTRB(a, audio ? line - 6 : line - 11, b, audio ? line - 3 : line - 7), audio ? snd : pic);
      }
    }
    canvas.drawRRect(
        RRect.fromLTRBR(ScrubBar.pad, line - 1.5, size.width - ScrubBar.pad, line + 1.5, const Radius.circular(2)), Paint()..color = const Color(0x4DFFFFFF));
    for (int i = 0; i < ms.length; i++) {
      final m = ms[i], a = _px(c, size, m.time);
      final b = _px(c, size, i + 1 < ms.length ? ms[i + 1].time : c.comp.duration);
      final color = Color(m.color);
      canvas.drawRect(Rect.fromLTRB(a, line - 1.5, math.max(a, b - 1.5), line + 1.5), Paint()..color = color.withValues(alpha: 0.55));
      canvas.drawRect(Rect.fromLTRB(a - 0.75, 3, a + 0.75, line + 4), Paint()..color = color);
      canvas.drawPath(Path()..addPolygon([Offset(a, 3), Offset(a + 7, 6), Offset(a, 9)], true), Paint()..color = color);
      _text(canvas, m.label, Offset(a + 9, 1), Color.lerp(color, Colors.white, 0.35)!, maxW: b - a - 12);
    }
    // win-60: stretches the user liked (green) or not (red)
    for (final m in TasteMarks.instance.of(c.project, c.comp)) {
      final a = _px(c, size, m.from), b = math.max(a + 2, _px(c, size, m.to));
      canvas.drawRect(Rect.fromLTRB(a, line + 3.5, b, line + 6.5), Paint()..color = m.good ? const Color(0xFF45C27C) : const Color(0xFFE5635B));
    }
  }

  @override
  bool shouldRepaint(covariant _ScrubBack old) => true;
}

/// What moves: played part, knob, the timeline's window, time under the mouse.
class _ScrubFront extends CustomPainter {
  final EditorController c;
  final TimelineViewState? view;
  final double? hover;
  final bool drag;
  _ScrubFront(this.c, this.view, this.hover, this.drag, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final line = size.height - 8;
    final r = view?.visibleRange;
    if (r != null && r.$2 - r.$1 < c.comp.duration * 0.995) {
      final box = Rect.fromLTRB(_px(c, size, r.$1), 0.5, _px(c, size, r.$2), size.height - 0.5);
      canvas.drawRect(box, Paint()..color = const Color(0x14FFFFFF));
      canvas.drawRect(
          box,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = const Color(0x55FFFFFF));
    }
    final x = _px(c, size, c.time);
    canvas.drawRRect(RRect.fromLTRBR(ScrubBar.pad, line - 2, x, line + 2, const Radius.circular(2)), Paint()..color = MA.accentHi);
    canvas.drawCircle(Offset(x, line), drag ? 7.5 : 6, Paint()..color = MA.accentHi);
    canvas.drawCircle(Offset(x, line), drag ? 3 : 2.2, Paint()..color = const Color(0xFF14171B));
    final h = hover;
    if (h == null) return;
    final hx = h.clamp(ScrubBar.pad, size.width - ScrubBar.pad).toDouble();
    if (!drag) canvas.drawRect(Rect.fromLTRB(hx - 0.5, 2, hx + 0.5, line + 3), Paint()..color = const Color(0x99FFFFFF));
    final t = drag ? c.time : (hx - ScrubBar.pad) / math.max(1.0, size.width - ScrubBar.pad * 2) * c.comp.duration;
    final at = (hx + 8 + 34 > size.width) ? hx - 40 : hx + 8;
    canvas.drawRRect(RRect.fromLTRBR(at - 4, line - 16, at + 32, line - 3, const Radius.circular(3)), Paint()..color = const Color(0xE6101317));
    _text(canvas, shortTime(t), Offset(at, line - 16), Colors.white, size: 10);
  }

  @override
  bool shouldRepaint(covariant _ScrubFront old) => true;
}
