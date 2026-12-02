// v4-layout: multi-item 3D layouts (ring carousel, TV wall, panel collage,
// fan-out, versus split, photo ring orbit, big canvas).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/ai/command_spec.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/engine/evaluator.dart';
import 'package:motionai/core/model/camera.dart';
import 'package:motionai/core/model/layer.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/core/presets/components.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';

Project project() {
  final p = Project(
    id: 'p',
    name: 'Layout',
    main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 10, background: 0xFF000000),
  );
  p.media['img'] = MediaAsset(id: 'img', type: MediaType.image, path: '/a.jpg', name: 'photo', width: 1200, height: 800);
  p.media['cut'] = MediaAsset(id: 'cut', type: MediaType.image, path: '/c.png', name: 'person', width: 600, height: 1200);
  p.media['logo'] = MediaAsset(id: 'logo', type: MediaType.image, path: '/l.png', name: 'logo', width: 500, height: 500);
  return p;
}

CommandResult run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

const layoutTypes = ['ring_carousel', 'tv_wall', 'panel_collage', 'fan_out', 'versus_split', 'photo_ring_orbit', 'big_canvas'];

/// Media args per type (a mix of photos, portraits, labels).
Map<String, dynamic> mediaArgs(String t) => switch (t) {
      'versus_split' => {
          'a': {'name': 'Ambani', 'media': 'cut', 'color': '#C62828'},
          'b': {'name': 'Adani', 'media': 'cut', 'color': '#1F5FA8'},
          'stats': [
            {'label': 'Net worth', 'a': 92.5, 'b': 84, 'unit': ' B'},
            {'label': 'Companies', 'a': 12, 'b': 9},
          ],
          'dim': 'b',
        },
      'photo_ring_orbit' => {
          'items': [
            {'media': 'cut', 'label': 'One'},
            'cut',
            {'media': 'cut', 'label': 'Three'},
            'cut',
            'cut',
          ],
          'center': 'logo',
        },
      _ => {
          'items': [
            {'media': 'img', 'label': 'First'},
            'cut',
            {'media': 'img', 'label': 'Third', 'tint': 'mono'},
            'img',
          ],
        },
    };

RenderItem? itemOf(List<RenderItem> items, String id) {
  for (final it in items) {
    if (it.layer.id == id) return it;
  }
  return null;
}

void main() {
  group('registration', () {
    test('every layout component is registered, labelled, builds with defaults and evaluates', () {
      for (final t in layoutTypes) {
        expect(Components.types, contains(t));
        expect(Components.label(t), isNot(t), reason: t);
        final p = project();
        final r = run(p, {'op': 'add_component', 'type': t, 'id': 'k', 'start': 0, 'duration': 5});
        expect(r.createdIds, isNotEmpty, reason: t);
        expect(p.main.layers.any((l) => l.id.startsWith('k_')), isTrue, reason: t);
        for (double time = 0; time < 5.2; time += 0.4) {
          Evaluator.evaluate(p.main, time);
        }
        // one atomic step: a failing follow-up restores everything
        final before = p.main.layers.length;
        final comps = p.comps.length;
        expect(() => run(p, {'op': 'batch', 'commands': [{'op': 'add_component', 'type': t, 'id': 'z', 'start': 0}, {'op': 'nope'}]}),
            throwsA(isA<CommandError>()));
        expect(p.main.layers.length, before, reason: t);
        expect(p.comps.length, comps, reason: t);
      }
    });

    test('with media, labels, no duration, sfx off and inside a precomp', () {
      for (final t in layoutTypes) {
        final p = project();
        run(p, {'op': 'add_component', 'type': t, 'id': 'k', 'sfx': false, ...mediaArgs(t)});
        expect(p.main.layers.where((l) => l.type == LayerType.audio), isEmpty, reason: t);
        expect(p.main.layers.any((l) => l.type == LayerType.image || l.type == LayerType.comp), isTrue, reason: t);
        for (double time = 0; time < 6; time += 0.5) {
          Evaluator.evaluate(p.main, time);
        }
        final q = project();
        run(q, {'op': 'add_comp', 'id': 'C1', 'name': 'Shot', 'duration': 6});
        run(q, {'op': 'add_component', 'in_comp': 'C1', 'type': t, 'id': 'k', 'start': 0, 'duration': 4, ...mediaArgs(t)});
        expect(q.comps['C1']!.layers.any((l) => l.id.startsWith('k_')), isTrue, reason: t);
      }
    });

    test('every layout component is documented with a WHEN hint', () {
      final at = commandSpec.indexOf('v4-layout >>>');
      expect(at, greaterThan(0));
      final block = commandSpec.substring(at, commandSpec.indexOf('<<< v4-layout'));
      for (final t in layoutTypes) {
        expect(block, contains('  $t {'), reason: t);
      }
      expect(RegExp('WHEN').allMatches(block).length, greaterThanOrEqualTo(layoutTypes.length));
    });
  });

  group('ring_carousel', () {
    test('the ring stops on each card in turn: front card centred at true size', () {
      final p = project();
      run(p, {'op': 'add_component', 'type': 'ring_carousel', 'id': 'k', 'start': 0, 'items': ['img', 'img', 'img', 'img'], 'dwell': 1.6});
      final g = p.main.requireLayer('k_g');
      expect(g.duration, closeTo(4 * 1.6 + 0.9, 1e-6));
      for (int k = 0; k < 4; k++) {
        final t = 0.9 + k * 1.6 + 0.2;
        final items = Evaluator.evaluate(p.main, t);
        final it = itemOf(items, 'k_c${k}_frame');
        expect(it, isNotNull, reason: 'card $k visible');
        final l = it!.layer;
        final c = it.project(l.width / 2, l.height / 2);
        expect(c.x, closeTo(960, 40), reason: 'card $k x');
        expect(c.y, closeTo(540, 40), reason: 'card $k y');
        final a = it.project(0, l.height / 2), z = it.project(l.width, l.height / 2);
        expect((z.x - a.x).abs(), closeTo(l.width, l.width * 0.12), reason: 'card $k true size');
      }
    });

    test('far cards turn to face the viewer and are dimmed', () {
      final p = project();
      run(p, {'op': 'add_component', 'type': 'ring_carousel', 'id': 'k', 'start': 0, 'items': ['img', 'img', 'img', 'img'], 'dwell': 1.6});
      const t = 1.3; // resting on card 0: card 2 is behind it
      expect(p.main.requireLayer('k_c2_f').prop(Props.rotation).valueAt(t)[1], 180);
      expect(p.main.requireLayer('k_c0_f').prop(Props.rotation).valueAt(t)[1], 0);
      final front = p.main.requireLayer('k_c0_shade').prop(Props.opacity).valueAt(t)[0];
      final back = p.main.requireLayer('k_c2_shade').prop(Props.opacity).valueAt(t)[0];
      expect(back, greaterThan(40));
      expect(front, lessThan(5));
      // the back card is drawn before (behind) the front card
      final items = Evaluator.evaluate(p.main, t);
      final ib = items.indexWhere((i) => i.layer.id == 'k_c2_frame');
      final iff = items.indexWhere((i) => i.layer.id == 'k_c0_frame');
      expect(ib, greaterThanOrEqualTo(0));
      expect(ib, lessThan(iff));
    });
  });

  group('tv_wall', () {
    test('pyramid of sets that switch on one by one, with a push-in', () {
      final p = project();
      run(p, {'op': 'add_component', 'type': 'tv_wall', 'id': 'k', 'start': 0, 'duration': 6, 'items': ['img', 'img', 'img', 'img', 'img', 'img']});
      for (int i = 0; i < 6; i++) {
        expect(p.main.layerById('k_tv$i'), isNotNull);
        expect(p.main.layerById('k_tv${i}_scan'), isNotNull);
      }
      final pic = p.main.requireLayer('k_tv5_pic').prop(Props.scale);
      expect(pic.valueAt(0.05)[1], 0);
      expect(pic.valueAt(5)[1], greaterThan(1));
      final s = p.main.requireLayer('k_g').prop(Props.scale);
      expect(s.valueAt(6)[0], greaterThan(s.valueAt(0)[0]));
      // pyramid: 3 + 2 + 1 rows (top row has one set)
      final ys = {for (int i = 0; i < 6; i++) p.main.requireLayer('k_tv$i').prop(Props.position).valueAt(0)[1].round()};
      expect(ys.length, 3);
    });
  });

  group('panel_collage', () {
    test('each panel is matted to its slanted shape and tinted', () {
      final p = project();
      run(p, {
        'op': 'add_component', 'type': 'panel_collage', 'id': 'k', 'start': 0, 'duration': 5,
        'items': [
          {'media': 'img', 'tint': 'red', 'label': 'Delhi'},
          {'media': 'img', 'tint': 'green'},
          {'media': 'img', 'tint': 'mono'},
        ],
      });
      for (int i = 0; i < 3; i++) {
        expect(p.main.requireLayer('k_p${i}_img').matte?.layerId, 'k_p${i}_matte');
      }
      expect(p.main.requireLayer('k_p0_img').effects.map((e) => e.type), contains('duotone'));
      expect(p.main.requireLayer('k_p2_img').effects.map((e) => e.type), contains('mono'));
      // staggered slide-in: panel 1 still travelling when panel 0 has landed
      final p0 = p.main.requireLayer('k_p0').prop(Props.position), p1 = p.main.requireLayer('k_p1').prop(Props.position);
      expect(p0.valueAt(0.8)[1].abs(), lessThan(1));
      expect(p1.valueAt(0.5)[1].abs(), greaterThan(1));
      expect(p0.valueAt(3)[1].abs(), lessThan(1e-6));
      expect(() => run(p, {'op': 'add_component', 'type': 'panel_collage', 'id': 'bad', 'items': [{'media': 'img', 'tint': 'plaid'}]}),
          throwsA(isA<CommandError>()));
    });
  });

  group('fan_out', () {
    test('a pile fans out; reverse gathers it back', () {
      final p = project();
      run(p, {'op': 'add_component', 'type': 'fan_out', 'id': 'k', 'start': 0, 'duration': 5, 'items': ['img', 'img', 'img', 'img', 'img']});
      double spreadAt(Project q, double t) {
        final xs = [for (int i = 0; i < 5; i++) q.main.requireLayer('k_c$i').prop(Props.position).valueAt(t)[0]];
        return xs.reduce((a, b) => a > b ? a : b) - xs.reduce((a, b) => a < b ? a : b);
      }

      expect(spreadAt(p, 0), lessThan(200));
      expect(spreadAt(p, 4.9), greaterThan(400));
      final q = project();
      run(q, {'op': 'add_component', 'type': 'fan_out', 'id': 'k', 'start': 0, 'duration': 5, 'reverse': true, 'items': ['img', 'img', 'img', 'img', 'img']});
      expect(spreadAt(q, 0), greaterThan(400));
      expect(spreadAt(q, 4.95), lessThan(200));
    });
  });

  group('versus_split', () {
    test('stats count up to their values, bars compare, one side dims', () {
      final p = project();
      run(p, {'op': 'add_component', 'type': 'versus_split', 'id': 'k', 'start': 0, 'duration': 6, ...mediaArgs('versus_split')});
      expect(p.main.requireLayer('k_s0_v0').text!.counter!.to, 92.5);
      expect(p.main.requireLayer('k_s1_v0').text!.counter!.to, 84);
      expect(p.main.requireLayer('k_s0_v1').text!.counter!.to, 12);
      expect(p.main.requireLayer('k_s0_f0').width, greaterThan(p.main.requireLayer('k_s1_f0').width));
      final dim = p.main.requireLayer('k_dim').prop(Props.opacity);
      expect(dim.valueAt(0.5)[0], 0);
      expect(dim.valueAt(5.2)[0], greaterThan(50));
      expect(p.main.requireLayer('k_divider').prop(Props.trim).valueAt(1)[1], 100);
    });
  });

  group('photo_ring_orbit', () {
    test('portraits orbit the emblem but stay upright', () {
      final p = project();
      run(p, {'op': 'add_component', 'type': 'photo_ring_orbit', 'id': 'k', 'start': 0, 'duration': 7, ...mediaArgs('photo_ring_orbit')});
      final face = p.main.requireLayer('k_face0');
      for (final t in [1.0, 3.5, 6.5]) {
        final m = Evaluator.worldMatrix(p.main, face, t).storage;
        expect(m[0], closeTo(1, 1e-6), reason: '$t');
        expect(m[1], closeTo(0, 1e-6), reason: '$t');
        expect(m[5], closeTo(1, 1e-6), reason: '$t');
      }
      final orbit = p.main.requireLayer('k_orbit').prop(Props.rotation);
      expect(orbit.valueAt(7)[2], isNot(orbit.valueAt(0)[2]));
      expect(p.main.layerById('k_thread0'), isNotNull);
      expect(p.main.layerById('k_hub_img'), isNotNull);
    });
  });

  group('big_canvas', () {
    test('a board precomp with a camera that visits every item', () {
      final p = project();
      run(p, {'op': 'add_component', 'type': 'big_canvas', 'id': 'k', 'start': 1, 'items': ['img', 'cut', 'img', 'img', 'img'], 'dwell': 2});
      final comp = p.comps['k_canvas']!;
      expect(comp.camera.mode, CameraMode.threeD);
      expect(comp.duration, closeTo(10, 1e-6));
      final l = p.main.requireLayer('k_layer');
      expect(l.compId, 'k_canvas');
      expect(l.start, 1);
      final poi = comp.camera.prop(CamProps.poi), pos = comp.camera.prop(CamProps.position);
      for (int i = 0; i < 5; i++) {
        final c = comp.requireLayer('k_c$i').prop(Props.position).valueAt(0);
        final at = poi.valueAt(i * 2.0);
        expect(at[0], closeTo(c[0], 1e-6), reason: 'aims at item $i');
        expect(at[1], closeTo(c[1], 1e-6), reason: 'aims at item $i');
      }
      for (double t = 0; t <= 10; t += 0.25) {
        expect(pos.valueAt(t)[2], lessThan(-200), reason: 'camera stays in front of the board at $t');
        Evaluator.evaluate(comp, t);
      }
      // the camera keeps moving (no dead holds)
      expect(pos.valueAt(0.5)[2], isNot(pos.valueAt(1.0)[2]));
    });

    test('free positions and overview', () {
      final p = project();
      run(p, {
        'op': 'add_component', 'type': 'big_canvas', 'id': 'k', 'start': 0, 'duration': 8, 'overview': 'both', 'connect': true,
        'items': [
          {'media': 'img', 'x': 0, 'y': 0, 'label': 'A'},
          {'media': 'img', 'x': 1.4, 'y': 0.3},
          {'media': 'cut', 'x': 0.5, 'y': 1.5, 'w': 0.3},
        ],
      });
      final comp = p.comps['k_canvas']!;
      expect(comp.requireLayer('k_c1').prop(Props.position).valueAt(0)[0], closeTo(1.4 * 1920, 1e-6));
      expect(comp.layerById('k_link1'), isNotNull);
      final pos = comp.camera.prop(CamProps.position);
      // overview: the camera starts and ends further away than on an item
      expect(pos.valueAt(0)[2], lessThan(pos.valueAt(3)[2]));
    });
  });

  group('paint', () {
    testWidgets('every layout component paints without exceptions', (tester) async {
      for (final t in layoutTypes) {
        final p = project();
        run(p, {'op': 'add_component', 'type': t, 'id': 'k', 'start': 0, 'duration': 4, ...mediaArgs(t)});
        for (final time in [0.3, 1.6, 3.2]) {
          await tester.pumpWidget(Directionality(
            textDirection: TextDirection.ltr,
            child: Center(child: FittedBox(child: CompositionCanvas(project: p, time: time, draft: true))),
          ));
          expect(tester.takeException(), isNull, reason: '$t at $time');
        }
      }
    });
  });
}
