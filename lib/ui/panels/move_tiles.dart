import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/commands/edit_commands.dart';
import '../../core/engine/evaluator.dart';
import '../../core/model/layer.dart';
import '../../core/model/project.dart';
import '../../core/presets/scene3d.dart';
import '../theme.dart';

/// win-56: camera moves shown as small moving pictures of a sample scene
/// (sky, hills, houses, a person), filmed by the real move.
class MoveTiles extends StatefulWidget {
  final void Function(String move) onPick;
  final double intensity;
  final String direction;
  const MoveTiles({super.key, required this.onPick, required this.intensity, required this.direction});

  static const seconds = 2.6;
  static final Map<String, Composition> _scenes = {};

  /// The sample scene with [move] on its camera.
  static Composition scene(String move, {double intensity = 0.5, String direction = 'right'}) =>
      _scenes.putIfAbsent('$move/$intensity/$direction', () {
        if (_scenes.length > 80) _scenes.clear();
        final comp = Composition(id: 'demo', name: 'Demo', width: 640, height: 360, fps: 30, duration: seconds);
        final p = Project(id: 'demo', name: 'Demo', main: comp);
        void box(String id, double w, double h, double x, double y, String color) =>
            EditCommands.runAtomic(p, {'op': 'add_layer', 'type': 'solid', 'id': id, 'width': w, 'height': h, 'position': [x, y, 0], 'color': color, 'duration': seconds});
        box('sky', 900, 520, 320, 180, '#2B4A6F');
        box('hill', 760, 170, 320, 270, '#3E6B57');
        box('left', 110, 150, 150, 225, '#B98A4A');
        box('right', 130, 190, 500, 205, '#A8663F');
        box('man', 44, 120, 320, 265, '#F1E3C2');
        box('post', 26, 300, 60, 230, '#15181C');
        EditCommands.runAtomic(p, {
          'op': 'make_3d', 'layers': ['sky', 'hill', 'left', 'right', 'man', 'post'], 'start': 0,
          'bands': {'sky': 'sky', 'hill': 'far', 'left': 'mid', 'right': 'mid', 'man': 'mid', 'post': 'near'},
        });
        EditCommands.runAtomic(p, {'op': 'camera_shot', 'move': move, 'target': 'man', 'start': 0, 'duration': seconds, 'intensity': intensity, 'direction': direction});
        return comp;
      });

  @override
  State<MoveTiles> createState() => _MoveTilesState();
}

class _MoveTilesState extends State<MoveTiles> {
  static const _fps = 15, _loops = 3;
  final _time = ValueNotifier<double>(0);
  Timer? _timer;
  int _frame = 0, _end = 0;
  String? _hover;

  @override
  void initState() {
    super.initState();
    _go(_loops);
  }

  /// Moves for a few rounds, then rests (nothing is drawn while it rests).
  void _go(int loops) {
    final round = (MoveTiles.seconds * _fps).round();
    _end = _frame + round * loops;
    _timer ??= Timer.periodic(const Duration(milliseconds: 1000 ~/ _fps), (_) {
      _frame++;
      _time.value = (_frame % round) / _fps;
      if (_frame >= _end && _hover == null) {
        _timer?.cancel();
        _timer = null;
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GridView.extent(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        maxCrossAxisExtent: 170,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.36,
        children: [
          for (final m in Scene3D.moves)
            MouseRegion(
              onEnter: (_) {
                setState(() => _hover = m);
                _go(1);
              },
              onExit: (_) => setState(() => _hover = null),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => widget.onPick(m),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _hover == m ? MA.accent : MA.stroke, width: _hover == m ? 1.6 : 1),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: RepaintBoundary(
                        child: CustomPaint(painter: MovePainter(MoveTiles.scene(m, intensity: widget.intensity, direction: widget.direction), _time)),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(Scene3D.moveLabel(m), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                  ),
                ]),
              ),
            ),
        ],
      );
}

/// Draws the boxes of a scene as seen by its camera (no widgets, no pictures).
class MovePainter extends CustomPainter {
  final Composition comp;
  final ValueNotifier<double> time;
  MovePainter(this.comp, this.time) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0B0D10));
    final k = size.width / comp.width;
    canvas.scale(k, size.height / comp.height);
    for (final i in Evaluator.evaluate(comp, time.value, velocity: false)) {
      if (i.layer.type != LayerType.solid || i.opacity <= 0) continue;
      final q = i.corners();
      if (q.any((v) => !v.x.isFinite || !v.y.isFinite)) continue;
      final path = Path()..addPolygon([for (final v in q) Offset(v.x, v.y)], true);
      canvas.drawPath(path, Paint()..color = Color(i.layer.color).withValues(alpha: i.opacity.clamp(0.0, 1.0)));
    }
  }

  @override
  bool shouldRepaint(MovePainter old) => old.comp != comp;
}
