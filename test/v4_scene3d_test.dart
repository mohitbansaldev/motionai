// v4-scene3d: lights, depth fog, light shafts, depth dust, camera rigs,
// camera_path, import_layered and the extruded text upgrade.
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/ai/command_spec.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/commands/scene3d_commands.dart';
import 'package:motionai/core/engine/evaluator.dart';
import 'package:motionai/core/model/camera.dart';
import 'package:motionai/core/model/effects_catalog.dart';
import 'package:motionai/core/model/layer.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/core/presets/scene3d.dart';
import 'package:motionai/core/presets/scene3d_lights.dart';
import 'package:motionai/core/presets/scene3d_rigs.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';

Project project() => Project(id: 'p', name: 'Scene', main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 10));

CommandResult run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

Map<String, dynamic> rect(String id, double w, double h, double x, double y, {String fill = '#888888'}) => {
      'op': 'add_layer', 'type': 'shape', 'id': id, 'kind': 'rect', 'width': w, 'height': h, 'position': [x, y, 0],
      'fill': fill, 'start': 0, 'duration': 10,
    };

/// A full-frame wall (far band) and a standing cut-out (mid band).
Project room() {
  final p = project();
  run(p, {
    'op': 'batch',
    'commands': [
      rect('wall', 1920, 1080, 960, 540, fill: '#6B6158'),
      rect('man', 300, 600, 960, 700, fill: '#3A2A20'),
      {'op': 'make_3d', 'bands': {'wall': 'far', 'man': 'mid'}, 'start': 0, 'contact_shadows': false, 'haze': 0},
    ],
  });
  return p;
}

List<double> camPos(Project p, double t) => p.main.camera.prop(CamProps.position).valueAt(t);
List<double> camPoi(Project p, double t) => p.main.camera.prop(CamProps.poi).valueAt(t);
double dist3(List<double> a, List<double> b) =>
    math.sqrt(math.pow(a[0] - b[0], 2) + math.pow(a[1] - b[1], 2) + math.pow(a[2] - b[2], 2));

void main() {
  group('lights', () {
    test('maths: falloff, cone, half-Lambert', () {
      expect(SceneLights.attenuation(0, 100), 1);
      expect(SceneLights.attenuation(100, 100), closeTo(0.5, 1e-9));
      expect(SceneLights.attenuation(5000, 0), 1);
      final axis = CameraRigs.vec([0, 0, 1]);
      expect(SceneLights.coneFactor(CameraRigs.vec([0, 0, 1]), axis, 60), 1);
      final off = CameraRigs.vec([math.sin(40 * math.pi / 180), 0, math.cos(40 * math.pi / 180)]);
      expect(SceneLights.coneFactor(off, axis, 60), 0);
    });

    test('a point light brightens and warms the cut-out, falls off on the far wall, casts its shadow onto the wall', () {
      final p = room();
      final r = run(p, {'op': 'add_light', 'id': 'key', 'kind': 'point', 'position': [600, 500, -1200], 'color': '#FFE0B0'});
      expect(r.createdIds, contains('key'));
      final key = p.main.requireLayer('key');
      expect(SceneLights.isLight(key), isTrue);
      expect(key.is3D, isTrue);
      final man = p.main.requireLayer('man'), wall = p.main.requireLayer('wall');
      final g = man.effectById('man_lit')!;
      expect(g.type, 'grade');
      final gm = g.params['gain']!.valueAt(0), gw = wall.effectById('wall_lit')!.params['gain']!.valueAt(0);
      expect(gm[0], greaterThan(100));
      expect(gm[0], greaterThan(gm[2]), reason: 'warm light');
      expect(gw[0], lessThan(gm[0]), reason: 'the wall is farther from the light');
      final cast = man.effectById('man_cast')!;
      expect(cast.type, 'shadow');
      expect(cast.params['distance']!.valueAt(0)[0], greaterThan(5));
      final ang = cast.params['angle']!.valueAt(0)[0];
      expect(ang, inInclusiveRange(0, 90), reason: 'light from the upper left throws the shadow down-right');
      expect(wall.effectById('wall_cast'), isNull, reason: 'the backdrop has nothing behind it');
      // Saved with the project.
      final back = Layer.fromJson(jsonDecode(jsonEncode(key.toJson())) as Map<String, dynamic>);
      expect(SceneLights.isLight(back), isTrue);
      expect(SceneLights.kindOf(back), 'point');
    });

    test('update_light re-bakes; a keyframed light gives keyframed grades; remove_light cleans up', () {
      final p = room();
      run(p, {'op': 'add_light', 'id': 'key', 'position': [600, 500, -1200]});
      final before = p.main.requireLayer('man').effectById('man_lit')!.params['gain']!.valueAt(0)[0];
      run(p, {'op': 'update_light', 'light': 'key', 'intensity': 200});
      final after = p.main.requireLayer('man').effectById('man_lit')!.params['gain']!.valueAt(0)[0];
      expect(after, greaterThan(before));
      run(p, {'op': 'update_light', 'light': 'key', 'intensity': 0, 'time': 0});
      run(p, {'op': 'update_light', 'light': 'key', 'intensity': 150, 'time': 4});
      final gain = p.main.requireLayer('man').effectById('man_lit')!.params['gain']!;
      expect(gain.isAnimated, isTrue);
      expect(gain.valueAt(4)[0], greaterThan(gain.valueAt(0)[0]));
      expect(() => run(p, {'op': 'update_light', 'light': 'man'}), throwsA(isA<CommandError>()));
      run(p, {'op': 'remove_light', 'light': 'key'});
      expect(p.main.layerById('key'), isNull);
      expect(p.main.requireLayer('man').effectById('man_lit'), isNull);
      expect(p.main.requireLayer('man').effectById('man_cast'), isNull);
    });

    test('a spot makes a soft pool on a large plane, removed with the light', () {
      final p = room();
      run(p, {'op': 'add_light', 'id': 'spot', 'kind': 'spot', 'position': [960, 540, -500], 'target': 'wall', 'cone': 40});
      final pool = p.main.requireLayer('wall__pool_spot');
      expect(pool.parentId, 'wall');
      expect(pool.is3D, isTrue);
      expect(pool.blendMode, 'screen');
      expect(pool.shape!.kind, 'ellipse');
      expect(pool.prop(Props.position).valueAt(0)[0], closeTo(960, 1));
      expect(pool.prop(Props.position).valueAt(0)[1], closeTo(540, 1));
      expect(pool.prop(Props.opacity).valueAt(0)[0], greaterThan(0));
      expect(SceneLights.takesLight(pool), isFalse);
      expect(p.main.indexOf('wall__pool_spot'), lessThan(p.main.indexOf('wall')));
      run(p, {'op': 'relight'});
      expect(p.main.layers.where((l) => l.id.startsWith('wall__pool_')).length, 1, reason: 'relight replaces, never duplicates');
      run(p, {'op': 'remove_light', 'all': true});
      expect(p.main.layerById('wall__pool_spot'), isNull);
      expect(() => run(p, {'op': 'add_light', 'kind': 'laser'}), throwsA(isA<CommandError>()));
    });
  });

  group('atmosphere', () {
    test('set_fog uses the comp fog (bands as distances) and shows on far layers', () {
      final p = room();
      run(p, {'op': 'set_fog', 'near': 'mid', 'far': 'sky', 'density': 60, 'color': '#AABBCC'});
      final z0 = Scene3D.homeZoom(p.main);
      expect(p.main.fog![0], closeTo(z0, 1e-6));
      expect(p.main.fog![1], closeTo(z0 * 4, 1e-6));
      expect(p.main.fog![2], 60);
      expect(p.main.fogColor, 0xFFAABBCC);
      final items = {for (final it in Evaluator.evaluate(p.main, 0)) it.layer.id: it};
      expect(items['wall']!.fog, greaterThan(items['man']!.fog));
      run(p, {'op': 'set_fog', 'enabled': false});
      expect(p.main.fog, isNull);
    });

    test('light_shafts: a soft screen-blended plane in depth (or flat on top)', () {
      final p = room();
      run(p, {'op': 'light_shafts', 'id': 'rays', 'from': 'top_left', 'amount': 50, 'color': '#FFD9A0'});
      final l = p.main.requireLayer('rays');
      expect(l.is3D, isTrue);
      expect(l.blendMode, 'screen');
      expect(SceneLights.isHelper(l), isTrue);
      final fx = l.effectById('rays_rays')!;
      expect(fx.type, 'light_rays');
      expect(fx.params['amount']!.valueAt(0)[0], 50);
      expect(l.masks.length, 1);
      expect(l.prop(Props.position).valueAt(0)[2], greaterThan(0), reason: 'behind the mid plane');
      run(p, {'op': 'light_shafts', 'id': 'top', 'flat': true});
      expect(p.main.requireLayer('top').is3D, isFalse);
      expect(p.main.indexOf('top'), 0);
      expect(() => run(p, {'op': 'light_shafts', 'from': 'nowhere'}), throwsA(isA<CommandError>()));
    });

    test('depth_dust: dust on several depth planes that parallax', () {
      final p = room();
      final r = run(p, {'op': 'depth_dust', 'id': 'dust'});
      expect(r.createdIds, ['dust_1', 'dust_2', 'dust_3']);
      final zs = [for (final id in r.createdIds) p.main.requireLayer(id).prop(Props.position).valueAt(0)[2]];
      expect(zs[0], lessThan(zs[1]));
      expect(zs[1], lessThan(zs[2]));
      for (final id in r.createdIds) {
        final l = p.main.requireLayer(id);
        expect(l.is3D, isTrue);
        expect(l.effects.single.type, 'particles');
        expect(l.effects.single.params['kind']!.valueAt(0)[0], kParticleKinds.indexOf('dust'));
      }
      // Lights leave dust alone.
      run(p, {'op': 'add_light', 'id': 'key'});
      expect(p.main.requireLayer('dust_1').effectById('dust_1_lit'), isNull);
      expect(() => run(p, {'op': 'depth_dust', 'depths': ['nowhere']}), throwsA(isA<CommandError>()));
    });
  });

  group('camera rigs', () {
    test('orbit_rig circles the target by the asked angle without stopping', () {
      final p = room();
      final p0 = camPos(p, 0);
      run(p, {'op': 'orbit_rig', 'target': 'man', 'angle': 30, 'start': 0, 'duration': 4, 'push': 0});
      final c = Scene3D.worldBox(p.main, p.main.requireLayer('man'), 0)!.center;
      expect(dist3(camPos(p, 0), p0), lessThan(1e-6));
      final a0 = math.atan2(p0[0] - c.x, p0[2] - c.z), a1 = math.atan2(camPos(p, 4)[0] - c.x, camPos(p, 4)[2] - c.z);
      var d = (a1 - a0).abs() * 180 / math.pi;
      if (d > 180) d = 360 - d;
      expect(d, closeTo(30, 0.5));
      expect(dist3(camPoi(p, 4), [c.x, c.y, c.z]), lessThan(1));
      expect(dist3(camPos(p, 2.1), camPos(p, 1.9)), greaterThan(5), reason: 'moving through the middle');
    });

    test('dolly_rig halves the distance; dolly_zoom keeps the target size', () {
      final p = room();
      final c = Scene3D.worldBox(p.main, p.main.requireLayer('man'), 0)!.center;
      final cv = [c.x, c.y, c.z];
      final d0 = dist3(camPos(p, 0), cv);
      final z0 = p.main.camera.prop(CamProps.zoom).valueAt(0)[0];
      run(p, {'op': 'dolly_rig', 'target': 'man', 'to': 0.5, 'start': 0, 'duration': 3, 'dolly_zoom': true});
      expect(dist3(camPos(p, 3), cv), closeTo(d0 / 2, 1));
      expect(p.main.camera.prop(CamProps.zoom).valueAt(3)[0], closeTo(z0 / 2, 2));
    });

    test('crane_rig rises by height; handheld is seeded, deterministic and leaves the move alone', () {
      final p = room();
      final y0 = camPos(p, 0)[1];
      run(p, {'op': 'crane_rig', 'height': 300, 'start': 0, 'duration': 3});
      expect(camPos(p, 3)[1], closeTo(y0 - 300, 0.5));
      final q = room();
      final r1 = run(q, {'op': 'handheld', 'seed': 3, 'amount': 50, 'start': 0, 'duration': 3});
      expect(r1.log.join(' '), contains('seed 3'));
      final rot = q.main.camera.prop(CamProps.rotation);
      expect(rot.isAnimated, isTrue);
      expect(rot.valueAt(0)[0].abs(), lessThan(1e-9), reason: 'eases in from zero');
      expect(rot.valueAt(1.5).any((v) => v.abs() > 1e-3), isTrue);
      expect(q.main.camera.prop(CamProps.position).isAnimated, isFalse);
      final q2 = room();
      run(q2, {'op': 'handheld', 'seed': 3, 'amount': 50, 'start': 0, 'duration': 3});
      expect(q2.main.camera.prop(CamProps.rotation).valueAt(1.3), rot.valueAt(1.3));
      final flat = project();
      flat.main.camera.mode = CameraMode.twoD;
      expect(() => run(flat, {'op': 'handheld'}), throwsA(isA<CommandError>()));
    });

    test('camera_path: one take through every point, aim leads, holds become push-ins', () {
      final p = room();
      final r = run(p, {
        'op': 'camera_path',
        'points': [
          {'time': 0, 'position': [960, 540, -2667], 'look_at': [960, 540, 0]},
          {'time': 2, 'position': [1400, 540, -1200], 'look_at': 'man'},
          {'time': 4, 'position': [600, 400, -900], 'look_at': [600, 500, 500]},
        ],
      });
      expect(r.log.join(' '), contains('Camera path through 3 points'));
      expect(dist3(camPos(p, 0), [960, 540, -2667]), lessThan(0.5));
      expect(dist3(camPos(p, 2), [1400, 540, -1200]), lessThan(2));
      expect(dist3(camPos(p, 4), [600, 400, -900]), lessThan(0.5));
      expect(dist3(camPoi(p, 0), [960, 540, 0]), lessThan(0.5));
      expect(dist3(camPoi(p, 4), [600, 500, 500]), lessThan(0.5));
      expect(dist3(camPos(p, 2.1), camPos(p, 1.9)), greaterThan(5), reason: 'no stop at the middle point');
      final hold = room();
      final rh = run(hold, {
        'op': 'camera_path',
        'points': [
          {'time': 0, 'position': [960, 540, -2667], 'look_at': [960, 540, 0]},
          {'time': 3, 'position': [960, 540, -2667], 'look_at': [960, 540, 0]},
        ],
      });
      expect(rh.log.join(' '), contains('push-in'));
      expect(camPos(hold, 3)[2], greaterThan(-2667));
      expect(() => run(p, {'op': 'camera_path', 'points': [{'time': 0, 'position': [0, 0, -100]}]}), throwsA(isA<CommandError>()));
      expect(
        () => run(p, {
          'op': 'camera_path',
          'points': [
            {'time': 0, 'position': [0, 0, -100]},
            {'time': 0.01, 'position': [10, 0, -100]},
          ],
        }),
        throwsA(isA<CommandError>()),
      );
    });
  });

  group('import_layered', () {
    Project withLayers(List<String> names) {
      final p = project();
      for (final n in names) {
        p.media[n] = MediaAsset(id: n, type: MediaType.image, path: '/nowhere/$n', name: n, width: 1920, height: 1080);
      }
      return p;
    }

    test('name prefixes → depth bands, stacked far → near, then make_3d', () {
      expect(Scene3dCommands.bandForName('bg_sky.png')!.$1, 'sky');
      expect(Scene3dCommands.bandForName('C:\\art\\FG-grass.png')!.$1, 'front');
      expect(Scene3dCommands.bandForName('hero.png'), isNull);
      expect(Scene3dCommands.bandForName('hero_a.png', {'hero': 'near'})!.$1, 'near');
      final p = withLayers(['fg_grass.png', 'char_man.png', 'bg_sky.png', 'mid_house.png', 'thing.png']);
      final r = run(p, {'op': 'import_layered', 'files': ['fg_grass.png', 'char_man.png', 'bg_sky.png', 'mid_house.png', 'thing.png']});
      final comp = p.main;
      expect(comp.indexOf('fg_grass'), 0, reason: 'nearest on top');
      expect(comp.indexOf('bg_sky'), comp.layers.length - 1);
      for (final id in ['fg_grass', 'char_man', 'bg_sky', 'mid_house', 'thing']) {
        expect(comp.requireLayer(id).is3D, isTrue, reason: id);
      }
      expect(Scene3D.bandOf(comp, comp.requireLayer('bg_sky'), 0), 'sky');
      expect(Scene3D.bandOf(comp, comp.requireLayer('mid_house'), 0), 'mid');
      expect(Scene3D.bandOf(comp, comp.requireLayer('fg_grass'), 0), 'front');
      double z(String id) => comp.requireLayer(id).prop(Props.position).valueAt(0)[2];
      expect(z('char_man'), lessThan(z('mid_house')), reason: 'characters stand in front of the mid set');
      expect(r.log.join(' '), contains('thing.png'));
    });

    test('errors: no files, unknown media, PSD, bad naming band', () {
      final p = withLayers(['bg_a.png']);
      p.media['art.psd'] = MediaAsset(id: 'art.psd', type: MediaType.image, path: '/x/art.psd', name: 'art.psd', width: 100, height: 100);
      expect(() => run(p, {'op': 'import_layered', 'files': []}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'import_layered', 'files': ['nope']}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'import_layered', 'files': ['art.psd']}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'import_layered', 'files': ['bg_a.png'], 'naming': {'bg': 'moon'}}), throwsA(isA<CommandError>()));
      expect(p.main.layers, isEmpty, reason: 'failed commands change nothing');
    });
  });

  group('extrude_text', () {
    test('bevel highlight and reflection sweep ride on the text; false removes them', () {
      final p = project();
      run(p, {'op': 'add_layer', 'type': 'text', 'id': 'title', 'text': 'HELLO', 'start': 0, 'duration': 6});
      final r = run(p, {'op': 'extrude_text', 'layer': 'title', 'depth': 20, 'bevel': true, 'sweep': {'start': 1, 'duration': 1}});
      final comp = p.main;
      expect(comp.requireLayer('title').text!.extrude, 20);
      expect(r.createdIds, containsAll(['title_bevel', 'title_sweep']));
      final bevel = comp.requireLayer('title_bevel'), sweep = comp.requireLayer('title_sweep');
      expect(bevel.parentId, 'title');
      expect(bevel.text!.extrude, 0);
      expect(comp.indexOf('title_bevel'), comp.indexOf('title') + 1, reason: 'bevel rim behind the face');
      expect(comp.indexOf('title_sweep'), comp.indexOf('title') - 1, reason: 'sweep over the face');
      expect(sweep.blendMode, 'screen');
      final c = sweep.masks.single.props['center']!;
      expect(c.valueAt(1)[0], lessThan(0));
      expect(c.valueAt(2)[0], greaterThan(sweep.width));
      run(p, {'op': 'extrude_text', 'layer': 'title', 'bevel': false, 'sweep': false});
      expect(comp.layerById('title_bevel'), isNull);
      expect(comp.layerById('title_sweep'), isNull);
      run(p, {'op': 'add_layer', 'type': 'solid', 'id': 's', 'color': '#FFFFFF', 'start': 0, 'duration': 5});
      expect(() => run(p, {'op': 'extrude_text', 'layer': 's'}), throwsA(isA<CommandError>()));
    });
  });

  group('integration', () {
    testWidgets('a lit, fogged, dusty set with shafts and an extruded title paints', (tester) async {
      final p = room();
      run(p, {
        'op': 'batch',
        'commands': [
          {'op': 'add_light', 'id': 'key', 'position': [600, 500, -1200]},
          {'op': 'add_light', 'id': 'spot', 'kind': 'spot', 'position': [960, 540, -500], 'target': 'wall'},
          {'op': 'add_light', 'id': 'amb', 'kind': 'ambient', 'intensity': 30, 'color': '#8090B0'},
          {'op': 'set_fog', 'density': 40},
          {'op': 'light_shafts', 'id': 'rays'},
          {'op': 'depth_dust', 'id': 'dust'},
          {'op': 'add_layer', 'type': 'text', 'id': 'title', 'text': '1947', 'start': 0, 'duration': 6},
          {'op': 'extrude_text', 'layer': 'title', 'bevel': true, 'sweep': true},
          {'op': 'orbit_rig', 'target': 'man', 'angle': 20, 'start': 0, 'duration': 4},
          {'op': 'handheld', 'start': 0, 'duration': 4},
        ],
      });
      for (final t in [0.0, 1.5, 3.0]) {
        await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: FittedBox(child: CompositionCanvas(project: p, time: t, draft: true))),
        ));
        expect(tester.takeException(), isNull, reason: 't = $t');
      }
    });

    test('documented for the AI', () {
      for (final op in Scene3dCommands.ops) {
        expect(EditCommands.ops, contains(op));
        expect(commandSpec, contains(op), reason: op);
      }
    });
  });
}
