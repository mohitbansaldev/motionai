import 'dart:math' as math;

import 'package:flutter/material.dart' hide Easing;

import '../../core/model/anim_prop.dart';
import '../../core/model/easing.dart';
import 'curve_strip.dart'; // win-60
import '../../state/editor_controller.dart';
import '../common.dart';
import '../theme.dart';

/// win-56: one animated property of the selection (or the camera).
class GraphChannel {
  final String label;
  final AnimProp prop;

  /// What the edit commands need to find it: target, prop, effect?, mask?.
  final Map<String, dynamic> ref;
  const GraphChannel(this.label, this.prop, this.ref);

  String get key => '${ref['target']}/${ref['effect'] ?? ref['mask'] ?? ''}/${ref['prop']}';

  /// Every property with keyframes, of the camera or the selected layer.
  static List<GraphChannel> of(EditorController c) {
    final out = <GraphChannel>[];
    void add(String target, Map<String, AnimProp> props, {String prefix = '', Map<String, dynamic> extra = const {}}) {
      props.forEach((k, p) {
        if (p.isAnimated) out.add(GraphChannel('$prefix${k.replaceAll('_', ' ')}', p, {'target': target, 'prop': k, ...extra}));
      });
    }

    final l = c.selectedLayer;
    if (c.cameraSelected || l == null) {
      add('camera', c.comp.camera.props);
      return out;
    }
    add(l.id, l.props);
    for (final e in l.effects) {
      add(l.id, e.params, prefix: '${e.type} · ', extra: {'effect': e.id});
    }
    for (final m in l.masks) {
      add(l.id, m.props, prefix: 'mask · ', extra: {'mask': m.id});
    }
    return out;
  }
}

/// win-56: the sums of the graph (no widgets, so they can be tested).
class GraphMath {
  /// Lowest and highest value of [p] between its keys, with some air.
  static (double, double) range(AnimProp p) {
    var lo = double.infinity, hi = -double.infinity;
    void see(double v) {
      if (!v.isFinite) return;
      lo = math.min(lo, v);
      hi = math.max(hi, v);
    }

    for (int i = 0; i < p.keyframes.length; i++) {
      final a = p.keyframes[i];
      a.value.forEach(see);
      if (i + 1 >= p.keyframes.length) break;
      final b = p.keyframes[i + 1];
      for (int s = 1; s < 16; s++) {
        final k = a.easing.transform(s / 16);
        for (int d = 0; d < p.dims; d++) {
          see(a.value[d] + (b.value[d] - a.value[d]) * k);
        }
      }
    }
    if (!lo.isFinite) return (0, 1);
    final air = hi - lo < 1e-6 ? math.max(1.0, hi.abs() * 0.1) : (hi - lo) * 0.15;
    return (lo - air, hi + air);
  }

  /// The two handles of an easing (as a bezier would have them).
  static (double, double, double, double) handles(Easing e) => switch (e.type) {
        EaseType.bezier => (e.x1, e.y1, e.x2, e.y2),
        EaseType.linear => (1 / 3, 1 / 3, 2 / 3, 2 / 3),
        EaseType.easeIn => (0.42, 0, 1, 1),
        EaseType.easeOut => (0, 0, 0.58, 1),
        _ => (0.33, 0, 0.67, 1),
      };

  static bool hasHandles(Easing e) =>
      const {EaseType.bezier, EaseType.linear, EaseType.easeIn, EaseType.easeOut, EaseType.easyEase}.contains(e.type);

  /// Where the key [i] may go: between its neighbours, on a frame.
  static double keyTime(AnimProp p, int i, double t, double frame) {
    final lo = i > 0 ? p.keyframes[i - 1].time + frame : 0.0;
    final hi = i + 1 < p.keyframes.length ? p.keyframes[i + 1].time - frame : double.infinity;
    final snapped = (t / frame).round() * frame;
    return hi < lo ? p.keyframes[i].time : snapped.clamp(lo, hi).toDouble();
  }
}

/// The graph editor inside the timeline: the value curve of one property on
/// the timeline's own time axis. Drag a point = its time and value, drag a
/// handle = the speed, double click = a new key, right click = remove.
class GraphPane extends StatefulWidget {
  final EditorController c;
  final double headerW;
  final double pxPerSec, scrollX;
  final void Function(double dx) onScroll;
  const GraphPane({super.key, required this.c, required this.headerW, required this.pxPerSec, required this.scrollX, required this.onScroll});

  @override
  State<GraphPane> createState() => GraphPaneState();
}

class GraphPaneState extends State<GraphPane> {
  String? _key;
  int _dim = 0; // the component whose points and handles can be moved
  int _sel = -1; // key index
  (double, double)? _frozen; // the scale while dragging

  /// 0 = a key, 1 = its outgoing handle, 2 = the incoming handle of the next key.
  (int, int)? _drag;

  EditorController get c => widget.c;
  static const _colors = [Color(0xFFEF6A6A), Color(0xFF5FCB8B), Color(0xFF7FB2E5)];
  static Color colorOf(int dim, int dims) => dims == 1 ? MA.accentHi : _colors[dim % 3];

  GraphChannel? _channel(List<GraphChannel> all) {
    for (final ch in all) {
      if (ch.key == _key) return ch;
    }
    return all.firstOrNull;
  }

  double x(double t) => t * widget.pxPerSec - widget.scrollX;
  double _t(double px) => (px + widget.scrollX) / widget.pxPerSec;
  static double y(double v, (double, double) r, double h) => h - 10 - (v - r.$1) / (r.$2 - r.$1) * (h - 20);
  static double _v(double py, (double, double) r, double h) => r.$1 + (h - 10 - py) / (h - 20) * (r.$2 - r.$1);

  Offset _keyAt(AnimProp p, int i, (double, double) r, double h) => Offset(x(p.keyframes[i].time), y(p.keyframes[i].value[_dim], r, h));

  (Offset, Offset)? _handlesOf(AnimProp p, int i, (double, double) r, double h) {
    if (i < 0 || i + 1 >= p.keyframes.length) return null;
    final a = p.keyframes[i], b = p.keyframes[i + 1];
    if (!GraphMath.hasHandles(a.easing)) return null;
    final (x1, y1, x2, y2) = GraphMath.handles(a.easing);
    final dt = b.time - a.time, dv = b.value[_dim] - a.value[_dim];
    Offset at(double px, double py) => Offset(x(a.time + px * dt), y(a.value[_dim] + py * dv, r, h));
    return (at(x1, y1), at(x2, y2));
  }

  (int, int)? _hit(AnimProp p, Offset at, (double, double) r, double h) {
    // Handles of the segments around the chosen key first: they lie on top.
    for (final i in [_sel, _sel - 1]) {
      final q = _handlesOf(p, i, r, h);
      if (q == null) continue;
      if ((q.$1 - at).distance < 9) return (i, 1);
      if ((q.$2 - at).distance < 9) return (i, 2);
    }
    (int, int)? best;
    var near = 12.0;
    var dim = _dim;
    for (int i = 0; i < p.keyframes.length; i++) {
      for (int d = 0; d < p.dims; d++) {
        final o = Offset(x(p.keyframes[i].time), y(p.keyframes[i].value[d], r, h));
        final dist = (o - at).distance - (d == _dim ? 1 : 0);
        if (dist < near) {
          near = dist;
          best = (i, 0);
          dim = d;
        }
      }
    }
    if (best != null) _dim = dim;
    return best;
  }

  void _run(GraphChannel ch, Map<String, dynamic> cmd, {bool record = true}) {
    final e = c.tryRun({...cmd, ...ch.ref}, record: record);
    if (e != null && mounted) showSnack(context, e);
  }

  void _dragTo(GraphChannel ch, Offset at, double h) {
    final d = _drag, r = _frozen, p = ch.prop;
    if (d == null || r == null || d.$1 >= p.keyframes.length) return;
    final k = p.keyframes[d.$1];
    if (d.$2 == 0) {
      final t = GraphMath.keyTime(p, d.$1, _t(at.dx), c.comp.frameDuration);
      final v = List.of(k.value)..[_dim] = _v(at.dy, r, h);
      final ease = k.easing.toJson();
      c.tryRun({
        'op': 'batch',
        'commands': [
          if ((t - k.time).abs() > kTimeEpsilon) {'op': 'remove_keyframe', 'time': k.time, ...ch.ref},
          {'op': 'set_keyframe', 'time': t, 'value': v, 'ease': ease, ...ch.ref},
        ],
      }, record: false);
      return;
    }
    if (d.$1 + 1 >= p.keyframes.length) return;
    final b = p.keyframes[d.$1 + 1];
    var (x1, y1, x2, y2) = GraphMath.handles(k.easing);
    final dt = b.time - k.time, dv = b.value[_dim] - k.value[_dim];
    final px = ((_t(at.dx) - k.time) / dt).clamp(0.0, 1.0).toDouble();
    final py = dv.abs() < 1e-6 ? null : ((_v(at.dy, r, h) - k.value[_dim]) / dv).clamp(-1.0, 2.0).toDouble();
    if (d.$2 == 1) {
      x1 = px;
      y1 = py ?? y1;
    } else {
      x2 = px;
      y2 = py ?? y2;
    }
    _run(ch, {'op': 'set_ease', 'time': k.time, 'ease': {'type': 'bezier', 'x1': x1, 'y1': y1, 'x2': x2, 'y2': y2}}, record: false);
  }

  /// win-60: a ready-made curve on one move (a key is chosen) or on all of them.
  void _curve(GraphChannel ch, String ease) {
    final p = ch.prop, one = _sel >= 0 && _sel < p.keyframes.length - 1;
    _run(ch, {
      'op': 'batch',
      'commands': [
        for (final (i, k) in p.keyframes.indexed)
          if (one ? i == _sel : i < p.keyframes.length - 1 && k.easing.type != EaseType.hold) {'op': 'set_ease', 'time': k.time, 'ease': ease, ...ch.ref},
      ],
    });
  }

  Offset _last = Offset.zero;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([c, c.timeNotifier]),
        builder: (context, _) {
          final all = GraphChannel.of(c);
          final ch = _channel(all);
          if (ch != null) {
            if (_dim >= ch.prop.dims) _dim = 0;
            if (_sel >= ch.prop.keyframes.length) _sel = -1;
          }
          return ColoredBox(
            color: MA.bg,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(width: widget.headerW, child: _list(all, ch)),
              Expanded(
                child: ch == null
                    ? _empty()
                    : Column(children: [
                        CurveStrip(
                          // win-60: on the move after the chosen key, or on every move of this property
                          hint: _sel >= 0 && _sel < ch.prop.keyframes.length - 1 ? 'This move' : 'All moves',
                          current: _sel >= 0 && _sel < ch.prop.keyframes.length ? ch.prop.keyframes[_sel].easing : null,
                          onPick: (ease) => _curve(ch, ease),
                        ),
                        Expanded(child: _graph(ch)),
                      ]),
              ),
            ]),
          );
        },
      );

  Widget _empty() => const Center(
        child: Text('Nothing here is animated. Select a layer (or the camera) that has keyframes.', style: TextStyle(fontSize: 12, color: MA.textDim)),
      );

  Widget _list(List<GraphChannel> all, GraphChannel? ch) => Container(
        decoration: const BoxDecoration(color: MA.surface, border: Border(right: BorderSide(color: MA.stroke))),
        child: ListView(padding: const EdgeInsets.symmetric(vertical: 4), children: [
          for (final o in all)
            InkWell(
              onTap: () => setState(() {
                _key = o.key;
                _sel = -1;
                _dim = 0;
              }),
              child: Container(
                color: o.key == ch?.key ? MA.surface4 : null,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: Row(children: [
                  Expanded(
                    child: Text(o.label, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: o.key == ch?.key ? MA.accentHi : MA.text)),
                  ),
                  if (o.prop.dims > 1)
                    for (int d = 0; d < o.prop.dims; d++)
                      Padding(
                        padding: const EdgeInsets.only(left: 3),
                        child: Container(width: 6, height: 6, decoration: BoxDecoration(color: colorOf(d, o.prop.dims), shape: BoxShape.circle)),
                      ),
                ]),
              ),
            ),
        ]),
      );

  Widget _graph(GraphChannel ch) => LayoutBuilder(builder: (context, box) {
        final h = box.maxHeight, p = ch.prop;
        final r = _frozen ?? GraphMath.range(p);
        final k = _sel >= 0 && _sel < p.keyframes.length ? p.keyframes[_sel] : null;
        return Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                final hit = _hit(p, d.localPosition, r, h);
                setState(() => _sel = hit?.$1 ?? -1);
                c.seek(hit == null || hit.$2 != 0 ? _t(d.localPosition.dx) : p.keyframes[hit.$1].time);
              },
              onDoubleTapDown: (d) {
                final t = c.comp.snapToFrame(math.max(0.0, _t(d.localPosition.dx)));
                if (p.keyframeAt(t) == null) _run(ch, {'op': 'set_keyframe', 'time': t, 'value': p.baseValueAt(t)});
              },
              onDoubleTap: () {},
              onSecondaryTapUp: (d) {
                final hit = _hit(p, d.localPosition, r, h);
                if (hit == null || hit.$2 != 0) return;
                _run(ch, {'op': 'remove_keyframe', 'time': p.keyframes[hit.$1].time});
                setState(() => _sel = -1);
              },
              onPanDown: (d) => _last = d.localPosition,
              onPanStart: (d) {
                _drag = _hit(p, _last, r, h);
                if (_drag == null) return;
                setState(() {
                  _frozen = r;
                  if (_drag!.$2 == 0) _sel = _drag!.$1;
                });
                c.beginGesture();
              },
              onPanUpdate: (d) {
                if (_drag == null) {
                  widget.onScroll(-d.delta.dx);
                } else {
                  _dragTo(ch, d.localPosition, h);
                }
              },
              onPanEnd: (_) => _end(),
              onPanCancel: _end,
              child: CustomPaint(painter: _GraphPainter(this, p, r, c.time, c.comp.duration)),
            ),
          ),
          if (k != null)
            Positioned(
              right: 8,
              top: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: MA.surface2, borderRadius: BorderRadius.circular(8), border: Border.all(color: MA.stroke)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('${k.time.toStringAsFixed(2)} s · ${k.value[_dim].toStringAsFixed(1)}  ', style: const TextStyle(fontSize: 11, color: MA.textDim)),
                  for (final (name, ease) in const [('Linear', 'linear'), ('Smooth', 'easy_ease'), ('Slow start', 'ease_in'), ('Slow end', 'ease_out'), ('Hold', 'hold')])
                    InkWell(
                      onTap: () => _run(ch, {'op': 'set_ease', 'time': k.time, 'ease': ease}),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                        child: Text(name, style: const TextStyle(fontSize: 11, color: MA.accentHi)),
                      ),
                    ),
                ]),
              ),
            ),
        ]);
      });

  void _end() {
    if (_drag != null) c.endGesture();
    _drag = null;
    if (_frozen != null && mounted) setState(() => _frozen = null);
  }
}

class _GraphPainter extends CustomPainter {
  final GraphPaneState s;
  final AnimProp p;
  final (double, double) r;
  final double time, duration;
  _GraphPainter(this.s, this.p, this.r, this.time, this.duration);

  void _text(Canvas canvas, String t, Offset at) {
    (TextPainter(text: TextSpan(text: t, style: const TextStyle(fontSize: 9.5, color: MA.textFaint)), textDirection: TextDirection.ltr)..layout()).paint(canvas, at);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final line = Paint()..color = MA.stroke;
    // Value lines on round numbers.
    final span = r.$2 - r.$1;
    final raw = span / math.max(2, size.height / 40);
    final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final step = [1, 2, 5, 10].map((m) => m * mag).firstWhere((v) => v >= raw, orElse: () => 10 * mag);
    for (double v = (r.$1 / step).ceil() * step; v <= r.$2; v += step) {
      final y = GraphPaneState.y(v, r, size.height);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
      _text(canvas, v.toStringAsFixed(step < 1 ? 2 : 0), Offset(3, y - 12));
    }
    for (int d = 0; d < p.dims; d++) {
      final on = d == s._dim;
      final color = GraphPaneState.colorOf(d, p.dims);
      final path = Path();
      for (double px = 0; px <= size.width; px += 2) {
        final y = GraphPaneState.y(p.baseValueAt(s._t(px))[d], r, size.height);
        px == 0 ? path.moveTo(px, y) : path.lineTo(px, y);
      }
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = on ? 2 : 1.2
            ..color = on ? color : color.withValues(alpha: 0.45));
      for (int i = 0; i < p.keyframes.length; i++) {
        final o = Offset(s.x(p.keyframes[i].time), GraphPaneState.y(p.keyframes[i].value[d], r, size.height));
        canvas.drawCircle(o, on ? 4.5 : 3, Paint()..color = on && i == s._sel ? Colors.white : color.withValues(alpha: on ? 1 : 0.5));
      }
    }
    for (final i in {s._sel, s._sel - 1}) {
      final q = s._handlesOf(p, i, r, size.height);
      if (q == null) continue;
      final a = s._keyAt(p, i, r, size.height), b = s._keyAt(p, i + 1, r, size.height);
      final arm = Paint()
        ..color = Colors.white54
        ..strokeWidth = 1.2;
      canvas.drawLine(a, q.$1, arm);
      canvas.drawLine(b, q.$2, arm);
      for (final o in [q.$1, q.$2]) {
        canvas.drawRect(Rect.fromCenter(center: o, width: 8, height: 8), Paint()..color = MA.accent);
      }
    }
    final x = s.x(time);
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), Paint()..color = MA.accentHi);
    final end = s.x(duration);
    if (end < size.width) canvas.drawRect(Rect.fromLTRB(end, 0, size.width, size.height), Paint()..color = const Color(0x66000000));
  }

  @override
  bool shouldRepaint(_GraphPainter old) => true;
}
