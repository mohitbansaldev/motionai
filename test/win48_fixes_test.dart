// win-48: fixes found while proving the Mohitflix recipe packs.
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/engine/evaluator.dart';
import 'package:motionai/core/model/layer.dart';
import 'package:motionai/core/model/project.dart';

Project _p() => Project(
      id: 'p48',
      name: 'Fixes',
      main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 10),
    );

void _run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

void main() {
  group('win-48 fixes', () {
    test('update_layer moves, scales and fades a layer (was silently ignored)', () {
      final p = _p();
      _run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'a', 'width': 100, 'height': 100, 'position': [100, 100], 'start': 0, 'duration': 5});
      _run(p, {'op': 'update_layer', 'layer': 'a', 'position': [500, 400], 'scale': [50, 50], 'opacity': 40});
      final l = p.main.layerById('a')!;
      expect(l.prop(Props.position).staticValue.sublist(0, 2), [500, 400]);
      expect(l.prop(Props.scale).staticValue.sublist(0, 2), [50, 50]);
      expect(l.prop(Props.opacity).staticValue.first, 40);
    });

    test('update_layer on a keyframed property explains itself', () {
      final p = _p();
      _run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'a', 'width': 100, 'height': 100, 'start': 0, 'duration': 5});
      _run(p, {'op': 'set_keyframe', 'target': 'a', 'prop': 'position', 'time': 0, 'value': [0, 0]});
      expect(() => _run(p, {'op': 'update_layer', 'layer': 'a', 'position': [5, 5]}), throwsA(isA<CommandError>()));
    });

    test('resizing a shape keeps it centred on its position', () {
      final p = _p();
      _run(p, {'op': 'add_layer', 'type': 'shape', 'kind': 'rect', 'id': 'r', 'width': 400, 'height': 200, 'position': [960, 540], 'start': 0, 'duration': 5});
      _run(p, {'op': 'update_layer', 'layer': 'r', 'height': 600});
      final l = p.main.layerById('r')!;
      final a = l.prop(Props.anchor).staticValue;
      expect(a[0], closeTo(200, 1e-6));
      expect(a[1], closeTo(300, 1e-6));
    });

    test('fading a null fades its children', () {
      final p = _p();
      _run(p, {'op': 'add_layer', 'type': 'null', 'id': 'n', 'start': 0, 'duration': 5});
      _run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'c', 'width': 100, 'height': 100, 'parent': 'n', 'start': 0, 'duration': 5});
      _run(p, {'op': 'set_property', 'target': 'n', 'prop': 'opacity', 'value': 50});
      final c = p.main.layerById('c')!;
      expect(Evaluator.nullOpacity(p.main, c, 1), closeTo(0.5, 1e-9));
      final item = Evaluator.evaluate(p.main, 1).firstWhere((i) => i.layer.id == 'c');
      expect(item.opacity, closeTo(0.5, 1e-9));
      _run(p, {'op': 'set_property', 'target': 'n', 'prop': 'opacity', 'value': 0});
      expect(Evaluator.evaluate(p.main, 1).where((i) => i.layer.id == 'c'), isEmpty);
    });
  });
}
