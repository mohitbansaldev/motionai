// win-50: lighter blends, mattes and comp shadows on export; sound in comps.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/engine/precomp.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';

Project _project() => Project(
      id: 'p',
      name: 'P',
      main: Composition(id: 'main', name: 'Main', width: 200, height: 100, fps: 30, duration: 10),
    );

void _run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

Future<ByteData> _render(WidgetTester tester, Project p, double t) async {
  final key = GlobalKey();
  await tester.pumpWidget(Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: RepaintBoundary(
        key: key,
        child: SizedBox(width: 200, height: 100, child: CompositionCanvas(project: p, time: t, videoFrames: const {})),
      ),
    ),
  ));
  late ByteData data;
  await tester.runAsync(() async {
    final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    img.dispose();
  });
  return data;
}

void _px(ByteData d, int x, int y, List<int> rgb, String why) {
  final o = (y * 200 + x) * 4;
  final got = [d.getUint8(o), d.getUint8(o + 1), d.getUint8(o + 2)];
  for (int i = 0; i < 3; i++) {
    expect(got[i], closeTo(rgb[i], 3), reason: '$why: got $got, want $rgb');
  }
}

void main() {
  testWidgets('multiply blends with what is below, in main and in a comp', (tester) async {
    final p = _project();
    _run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'bg', 'width': 200, 'height': 100, 'color': '#808080', 'position': [100, 50, 0]});
    _run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'm', 'width': 40, 'height': 40, 'color': '#FF8000', 'position': [50, 50, 0]});
    _run(p, {'op': 'update_layer', 'layer': 'm', 'blend': 'multiply'});
    var d = await _render(tester, p, 1);
    _px(d, 50, 50, [128, 64, 0], 'blended');
    _px(d, 100, 50, [128, 128, 128], 'beside');
    _px(d, 31, 31, [128, 64, 0], 'corner of the blended box');
    _px(d, 28, 28, [128, 128, 128], 'just outside the box');

    // In a comp over a coloured main layer: blends only with the comp's own layers.
    final q = _project();
    _run(q, {'op': 'add_layer', 'type': 'solid', 'id': 'red', 'width': 200, 'height': 100, 'color': '#FF0000', 'position': [100, 50, 0]});
    _run(q, {'op': 'add_comp', 'id': 'C', 'width': 200, 'height': 100, 'duration': 10});
    _run(q, {'op': 'add_layer', 'in_comp': 'C', 'type': 'solid', 'id': 'g', 'width': 60, 'height': 60, 'color': '#808080', 'position': [50, 50, 0]});
    _run(q, {'op': 'add_layer', 'in_comp': 'C', 'type': 'solid', 'id': 'y', 'width': 120, 'height': 20, 'color': '#00FF80', 'position': [90, 50, 0]});
    _run(q, {'op': 'update_layer', 'in_comp': 'C', 'layer': 'y', 'blend': 'multiply'});
    _run(q, {'op': 'add_layer', 'type': 'comp', 'comp': 'C', 'id': 'cl', 'position': [100, 50, 0]});
    d = await _render(tester, q, 1);
    _px(d, 50, 50, [0, 128, 64], 'over the grey box');
    _px(d, 120, 50, [0, 255, 128], 'over nothing in the comp: the layer itself');
    _px(d, 180, 20, [255, 0, 0], 'main shows through the empty comp');
  });

  testWidgets('a small matte cuts the layer exactly, and inverted', (tester) async {
    for (final inverse in [false, true]) {
      final p = _project();
      _run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'bg', 'width': 200, 'height': 100, 'color': '#0000FF', 'position': [100, 50, 0]});
      _run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'k', 'width': 40, 'height': 30, 'color': '#FFFFFF', 'position': [70, 45, 0]});
      _run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'w', 'width': 200, 'height': 100, 'color': '#00FF00', 'position': [100, 50, 0]});
      _run(p, {'op': 'update_layer', 'layer': 'w', 'matte': {'layer': 'k', 'mode': inverse ? 'alpha_inverted' : 'alpha'}});
      final inside = inverse ? [0, 0, 255] : [0, 255, 0], outside = inverse ? [0, 255, 0] : [0, 0, 255];
      final d = await _render(tester, p, 1);
      _px(d, 70, 45, inside, 'centre, inverse $inverse');
      _px(d, 51, 31, inside, 'corner, inverse $inverse');
      _px(d, 47, 45, outside, 'left of it, inverse $inverse');
      _px(d, 150, 80, outside, 'far away, inverse $inverse');
    }
  });

  testWidgets('shadow of a heavy comp: one snapshot, same place', (tester) async {
    final p = _project();
    _run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'bg', 'width': 200, 'height': 100, 'color': '#FFFFFF', 'position': [100, 50, 0]});
    _run(p, {'op': 'add_comp', 'id': 'C', 'width': 60, 'height': 40, 'duration': 10});
    for (int i = 0; i < 22; i++) {
      _run(p, {'op': 'add_layer', 'in_comp': 'C', 'type': 'solid', 'id': 's$i', 'width': 60, 'height': 40, 'color': '#FF0000', 'position': [30, 20, 0]});
    }
    _run(p, {'op': 'add_layer', 'type': 'comp', 'comp': 'C', 'id': 'cl', 'position': [60, 40, 0]});
    _run(p, {'op': 'add_effect', 'layer': 'cl', 'effect': 'shadow', 'params': {'distance': 20, 'angle': 0, 'blur': 0, 'opacity': 100}});
    final d = await _render(tester, p, 1);
    _px(d, 60, 40, [255, 0, 0], 'the comp');
    _px(d, 100, 40, [0, 0, 0], 'its shadow, 20 px to the right');
    _px(d, 130, 40, [255, 255, 255], 'past the shadow');
  });

  test('sound inside comps reaches the export mix at the right time', () {
    final p = _project();
    p.media['a'] = MediaAsset(id: 'a', name: 'a', type: MediaType.audio, path: 'a.wav', width: 0, height: 0, duration: 30);
    _run(p, {'op': 'add_comp', 'id': 'C', 'width': 200, 'height': 100, 'duration': 6});
    _run(p, {'op': 'add_layer', 'in_comp': 'C', 'type': 'audio', 'id': 'au', 'media': 'a', 'start': 1, 'duration': 4, 'source_in': 2});
    _run(p, {'op': 'set_property', 'in_comp': 'C', 'target': 'au', 'prop': 'volume', 'value': 50});
    _run(p, {'op': 'add_layer', 'in_comp': 'C', 'type': 'audio', 'id': 'off', 'media': 'a', 'start': 0, 'duration': 4});
    _run(p, {'op': 'update_layer', 'in_comp': 'C', 'layer': 'off', 'visible': false});
    _run(p, {'op': 'add_layer', 'type': 'comp', 'comp': 'C', 'id': 'cl', 'start': 5, 'duration': 3});
    final a = Precomp.nestedAudio(p, 10);
    expect(a, hasLength(1));
    expect(a.single['start'], closeTo(6, 1e-6));
    expect(a.single['duration'], closeTo(2, 1e-6)); // cut where the comp layer ends
    expect(a.single['sourceIn'], closeTo(2, 1e-6));
    expect(a.single['volume'], closeTo(0.5, 1e-6));

    // A trimmed comp starts in the middle of the sound.
    p.main.requireLayer('cl').sourceIn = 3;
    final b = Precomp.nestedAudio(p, 10).single;
    expect(b['start'], closeTo(5, 1e-6));
    expect(b['sourceIn'], closeTo(4, 1e-6));
    expect(b['duration'], closeTo(2, 1e-6));

    expect([for (final c in Precomp.shownComps(p, p.main)) c.id], ['main', 'C']);
    p.main.requireLayer('cl').visible = false;
    expect(Precomp.nestedAudio(p, 10), isEmpty);
    expect([for (final c in Precomp.shownComps(p, p.main)) c.id], ['main']);
  });
}
