import 'package:flutter/material.dart' hide Easing;

import '../../core/model/easing.dart';
import '../theme.dart';

/// win-60: ready-made curves: a picture of each, one click puts it on.
class CurveStrip extends StatelessWidget {
  final String hint;
  final Easing? current;
  final void Function(String ease) onPick;
  const CurveStrip({super.key, required this.hint, required this.onPick, this.current});

  static const height = 58.0;

  /// name shown, ease, what it is for.
  static const curves = [
    ('S curve', 's_curve', 'Starts slowly, fast in the middle, stops slowly: camera moves'),
    ('Soft S', 's_soft', 'A gentle S: slow, calm moves'),
    ('Strong S', 's_strong', 'A hard S: jumps from one thing to the next'),
    ('Arrive, drift', 'arrive_drift', 'Comes in fast, then goes on very slowly'),
    ('Soft stop', 'smooth_out', 'Fast start, long soft landing: things flying in'),
    ('Soft start', 'smooth_in', 'Slow start, fast end: things leaving'),
    ('Quick stop', 'expo_out', 'Very fast in, then still'),
    ('Whip', 'whip', 'Almost all of the move in one moment'),
    ('Late S', 's_late', 'Waits, then moves'),
    ('Early S', 's_early', 'Goes at once, lands long'),
    ('Overshoot', 'overshoot', 'Goes a little too far and comes back: cards, photos'),
    ('Small overshoot', 'overshoot_soft', 'A light touch of overshoot'),
    ('Take a run', 'anticipate_overshoot', 'Goes back first, then past the end'),
    ('Bounce', 'bounce', 'Falls and bounces'),
    ('Elastic', 'elastic', 'Springs around the end'),
    ('Straight', 'linear', 'One speed all the way'),
    ('Drift', 'drift', 'Long, nearly even move'),
    ('Jump', 'hold', 'Stays, then jumps to the next key'),
  ];

  static bool same(Easing? a, Easing b) =>
      a != null && a.type == b.type && (a.type != EaseType.bezier || (a.x1 - b.x1).abs() + (a.y1 - b.y1).abs() + (a.x2 - b.x2).abs() + (a.y2 - b.y2).abs() < 0.02);

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        decoration: const BoxDecoration(color: MA.surface, border: Border(bottom: BorderSide(color: MA.stroke))),
        child: Row(children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(hint, style: const TextStyle(fontSize: 10.5, color: MA.textDim))),
          Expanded(
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final (name, ease, tip) in curves)
                Tooltip(
                  message: tip,
                  child: InkWell(
                    onTap: () => onPick(ease),
                    child: Container(
                      width: 66,
                      margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                      decoration: BoxDecoration(
                        color: MA.surface2,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: same(current, Easing.parse(ease)) ? MA.accentHi : MA.stroke),
                      ),
                      child: Column(children: [
                        Expanded(child: CustomPaint(size: Size.infinite, painter: _CurvePainter(Easing.parse(ease)))),
                        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9, color: MA.text)),
                        const SizedBox(height: 2),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      );
}

class _CurvePainter extends CustomPainter {
  final Easing e;
  _CurvePainter(this.e);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width - 20, h = size.height - 14;
    final path = Path();
    for (int i = 0; i <= 40; i++) {
      final t = i / 40, v = e.type == EaseType.hold && i == 40 ? 1.0 : e.transform(t);
      final o = Offset(10 + t * w, 7 + (1 - v) * h);
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas.clipRect(Offset.zero & size);
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..color = MA.accentHi);
  }

  @override
  bool shouldRepaint(_CurvePainter old) => old.e != e;
}
