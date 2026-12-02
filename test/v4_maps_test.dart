// v4-maps: custom map regions (provinces, dashed disputed areas) and geo_attach
// (any layer pinned to / travelling on a geo layer).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/ai/command_spec.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/commands/geo_commands.dart';
import 'package:motionai/core/geo/geo_projection.dart';
import 'package:motionai/core/geo/geo_spec.dart';
import 'package:motionai/core/model/layer.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/core/presets/world_map.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';

Project project() => Project(id: 'p', name: 'Geo', main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 10));

CommandResult run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

// A rough box around Kalat (Balochistan), [lon, lat].
const kalat = [
  [65.0, 27.5],
  [67.5, 27.5],
  [67.5, 30.0],
  [65.0, 30.0],
];

void main() {
  setUpAll(() => WorldMap.load(File('assets/world_countries.json').readAsStringSync()));

  group('regions', () {
    test('add_geo keeps regions; JSON round trip keeps the signature', () {
      final p = project();
      run(p, {
        'op': 'add_geo', 'id': 'm', 'focus': 'Pakistan',
        'regions': [
          {'points': kalat, 'fill': '#F2D21B', 'label': 'Kalat', 'extrude': 10},
          {'points': kalat, 'dashed': true, 'stroke': '#FFFFFF', 'from': 0.3, 'to': 0.6},
        ],
      });
      final g = p.main.requireLayer('m').geo!;
      expect(g.regions.length, 2);
      expect(g.regions.first.label, 'Kalat');
      expect(g.regions.first.fill, 0xFFF2D21B);
      expect(g.regions.last.dashed, isTrue);
      expect(g.regions.last.fill, isNull);
      expect(g.regions.first.ring.length, 8);
      final back = Layer.fromJson(jsonDecode(jsonEncode(p.main.requireLayer('m').toJson())) as Map<String, dynamic>);
      expect(back.geo!.regions.length, 2);
      expect(back.geo!.signature, g.signature);
    });

    test('a region changes the signature; bad regions are rejected', () {
      final p = project();
      run(p, {'op': 'add_geo', 'id': 'm'});
      final before = p.main.requireLayer('m').geo!.signature;
      run(p, {'op': 'update_geo', 'layer': 'm', 'regions': [{'points': kalat}]});
      expect(p.main.requireLayer('m').geo!.signature, isNot(before));
      expect(() => run(p, {'op': 'update_geo', 'layer': 'm', 'regions': [{'points': [[65, 27], [66, 28]]}]}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'update_geo', 'layer': 'm', 'regions': [{'fill': '#FF0000'}]}), throwsA(isA<CommandError>()));
      expect(p.main.requireLayer('m').geo!.regions.length, 1, reason: 'a failed batch changes nothing');
    });

    testWidgets('solid and dashed regions paint on every projection', (tester) async {
      final p = project();
      run(p, {
        'op': 'add_geo', 'id': 'm', 'focus': 'Pakistan',
        'regions': [
          {'points': kalat, 'fill': '#F2D21B', 'label': 'Kalat', 'extrude': 12, 'from': 0, 'to': 0.5},
          {'points': kalat, 'dashed': true, 'fill': '#40FF0000', 'label': 'Disputed', 'from': 0, 'to': 1},
        ],
        'reveal': {'start': 0, 'duration': 2},
      });
      for (final pr in GeoProjections.all) {
        run(p, {'op': 'update_geo', 'layer': 'm', 'projection': pr});
        await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: FittedBox(child: CompositionCanvas(project: p, time: 1.0, draft: true))),
        ));
        expect(tester.takeException(), isNull, reason: pr);
      }
    });
  });

  group('geo_attach', () {
    test('a pinned layer sits on its place and follows a map flight', () {
      final p = project();
      run(p, {'op': 'add_geo', 'id': 'm', 'projection': 'mercator', 'center': [70, 25], 'zoom': 4, 'start': 0, 'duration': 10});
      run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'ship', 'color': '#FFFFFF', 'width': 40, 'height': 20, 'start': 0, 'duration': 10});
      // Still map: one static value at the map centre = the frame centre.
      run(p, {'op': 'geo_attach', 'layer': 'ship', 'map': 'm', 'at': [70, 25]});
      final pos = p.main.requireLayer('ship').prop(Props.position);
      expect(pos.isAnimated, isFalse);
      expect(pos.valueAt(0)[0], closeTo(960, 1e-6));
      expect(pos.valueAt(0)[1], closeTo(540, 1e-6));
      // The map flies east: the pinned layer slides west on screen, staying on its place.
      run(p, {'op': 'geo_fly', 'layer': 'm', 'to': [90, 25], 'zoom': 4, 'start': 1, 'duration': 2, 'arc': false});
      run(p, {'op': 'geo_attach', 'layer': 'ship', 'map': 'm', 'at': [70, 25]});
      expect(pos.isAnimated, isTrue);
      expect(pos.valueAt(0)[0], closeTo(960, 1e-6));
      expect(pos.valueAt(5)[0], lessThan(960));
      final map = p.main.requireLayer('m');
      final want = GeoCommands.compPoint(map, 70, 25, 5);
      expect(pos.valueAt(5)[0], closeTo(want.x, 1e-6));
      expect(pos.valueAt(5)[1], closeTo(want.y, 1e-6));
    });

    test('a layer travels along a path, turns to face it and scales with the zoom', () {
      final p = project();
      run(p, {'op': 'add_geo', 'id': 'm', 'projection': 'mercator', 'center': [70, 20], 'zoom': 4, 'start': 0, 'duration': 10});
      run(p, {'op': 'geo_fly', 'layer': 'm', 'to': [70, 20], 'zoom': 8, 'start': 0, 'duration': 4, 'arc': false});
      run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'ship', 'color': '#FFFFFF', 'width': 40, 'height': 20, 'start': 0, 'duration': 10});
      final r = run(p, {
        'op': 'geo_attach', 'layer': 'ship', 'map': 'm', 'path': [[60, 20], [80, 20]], 'start': 0, 'duration': 4,
        'ease': 'linear', 'orient': true, 'scale_with_zoom': true,
      });
      expect(r.log.join(' '), contains('travels'));
      final l = p.main.requireLayer('ship');
      final map = p.main.requireLayer('m');
      final a = GeoCommands.compPoint(map, 60, 20, 0), b = GeoCommands.compPoint(map, 80, 20, 4);
      expect(l.prop(Props.position).valueAt(0)[0], closeTo(a.x, 1e-3));
      expect(l.prop(Props.position).valueAt(4)[0], closeTo(b.x, 1e-3));
      expect(l.prop(Props.position).valueAt(4)[0], greaterThan(l.prop(Props.position).valueAt(0)[0]));
      // Heading east on screen = 0° (within a little great-circle bend).
      expect(l.prop(Props.rotation).valueAt(2)[2].abs(), lessThan(8));
      // The map zooms 4 → 8: the unit doubles in size.
      expect(l.prop(Props.scale).valueAt(4)[0], closeTo(200, 1e-6));
    });

    test('errors: missing map, same layer, parented layer, no place; documented', () {
      final p = project();
      run(p, {'op': 'add_geo', 'id': 'm'});
      run(p, {'op': 'add_layer', 'type': 'null', 'id': 'n', 'start': 0, 'duration': 5});
      run(p, {'op': 'add_layer', 'type': 'solid', 'id': 's', 'color': '#FFFFFF', 'start': 0, 'duration': 5});
      expect(() => run(p, {'op': 'geo_attach', 'layer': 's', 'at': [0, 0]}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'geo_attach', 'layer': 'm', 'map': 'm', 'at': [0, 0]}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'geo_attach', 'layer': 's', 'map': 'm'}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'geo_attach', 'layer': 's', 'map': 'm', 'path': [[0, 0]]}), throwsA(isA<CommandError>()));
      run(p, {'op': 'update_layer', 'layer': 's', 'parent': 'n'});
      expect(() => run(p, {'op': 'geo_attach', 'layer': 's', 'map': 'm', 'at': [0, 0]}), throwsA(isA<CommandError>()));
      expect(EditCommands.ops, contains('geo_attach'));
      expect(commandSpec, contains('geo_attach'));
      expect(commandSpec, contains('regions?:'));
    });
  });
}
