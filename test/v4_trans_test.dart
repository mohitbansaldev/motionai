// v4-trans: more documentary transitions (brush_wipe, bubble_mask, light_door,
// cloud_clear, paper_slide_stack, camera_whip_3d, spin_zoom, seamless_push,
// tv_off_on, match_shape) and their effects (brush_reveal, shape_reveal,
// cloud_bank). The generic checks (eased keys, cut on time, SFX peak on the
// cut, one undo step, paints at several moments) run for these types too in
// test/v2_transitions_test.dart, which loops over DocTransitions.types.
import 'dart:io';

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/ai/command_spec.dart';
import 'package:motionai/audio/audio_cache.dart';
import 'package:motionai/audio/sfx_library.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/model/effects_catalog.dart';
import 'package:motionai/core/model/layer.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/core/presets/doc_transitions.dart';
import 'package:motionai/core/presets/templates.dart';
import 'package:motionai/core/presets/transition_registry.dart';
import 'package:motionai/director/sfx.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';
import 'package:motionai/ui/preview/fx/v4_trans_painters.dart';

Project newProject({double w = 1920, double h = 1080}) => Project(
      id: 'p',
      name: 'v4-trans',
      main: Composition(id: 'main', name: 'Main', width: w, height: h, fps: 30, duration: 10),
    );

CommandResult run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

/// Two shots: a (0..5 s) and b (5..10 s).
Project twoShots({double w = 1920, double h = 1080}) {
  final p = newProject(w: w, h: h);
  run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'b', 'color': '#806040', 'start': 5, 'duration': 5});
  run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'a', 'color': '#304060', 'start': 0, 'duration': 5});
  return p;
}

const v4Types = [
  'brush_wipe', 'bubble_mask', 'light_door', 'cloud_clear', 'paper_slide_stack', 'camera_whip_3d', 'spin_zoom',
  'seamless_push', 'tv_off_on', 'match_shape',
];

const v4Effects = ['brush_reveal', 'shape_reveal', 'cloud_bank'];

Effect effectOf(Layer l, String type) => l.effects.firstWhere((e) => e.type == type);

void main() {
  late Directory tmp;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('v4trans');
    SfxLibrary.dir = tmp.path;
    AudioCache.clear();
  });
  tearDown(() {
    SfxLibrary.dir = null;
    AudioCache.clear();
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('catalog', () {
    test('every v4 transition is registered, documented, has real sounds and a template', () {
      final names = <String>[];
      DocTransitions.registerAll((name, fn) => names.add(name));
      for (final t in v4Types) {
        final d = DocTransitions.byId(t);
        expect(d, isNotNull, reason: t);
        expect(names, contains(t));
        expect(commandSpec, contains(t), reason: t);
        expect(d!.duration, greaterThan(0));
        expect(d.pre, inInclusiveRange(0, 1));
        for (final s in d.sounds) {
          expect(Sfx.all, contains(s), reason: '$t sound $s');
        }
        final tpl = SceneTemplates.byId('doc_tr_$t');
        expect(tpl, isNotNull, reason: t);
        expect(tpl!.category, 'Transitions');
      }
      expect(DocTransitions.types.toSet().length, DocTransitions.types.length, reason: 'unique ids');
      expect(DocTransitions.types, isNot(contains('zoom_through')), reason: 'duplicate of zoom_blur / push_through');
      TransitionRegistry.addRegistrar(DocTransitions.registerAll);
      expect(TransitionRegistry.has('brush_wipe'), isTrue);
    });

    test('new effects exist, are documented and in a known category', () {
      for (final e in v4Effects) {
        final d = EffectsCatalog.byType(e);
        expect(d, isNotNull, reason: e);
        expect(commandSpec, contains(e), reason: e);
        expect(EffectsCatalog.categories, contains(d!.category));
      }
      expect(EffectsCatalog.paramDef('shape_reveal', 'kind')!.options, ['circle', 'bubble']);
      expect(EffectsCatalog.paramDef('cloud_bank', 'axis')!.options, ['horizontal', 'vertical']);
    });
  });

  group('types', () {
    test('brush_wipe keys the brush reveal on the incoming over the window', () {
      final p = twoShots();
      run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'brush_wipe', 'sound': false, 'params': {'direction': 'down', 'angle': 0, 'strokes': 4}});
      final e = effectOf(p.main.layerById('b')!, 'brush_reveal');
      expect(e.params['progress']!.valueAt(4.5)[0], 0);
      expect(e.params['progress']!.valueAt(5.5)[0], 100);
      expect(e.params['angle']!.staticValue[0], 90);
      expect(e.params['strokes']!.staticValue[0], 4);
      expect(p.main.indexOf('b'), lessThan(p.main.indexOf('a')), reason: 'painted on top');
    });

    test('bubble_mask grows from the point (percent of the incoming box)', () {
      final p = twoShots();
      run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'bubble_mask', 'sound': false, 'params': {'shape': 'bubble', 'point': [480, 270]}});
      final e = effectOf(p.main.layerById('b')!, 'shape_reveal');
      expect(e.params['kind']!.staticValue[0], 1);
      expect(e.params['cx']!.staticValue[0], closeTo(25, 0.5));
      expect(e.params['cy']!.staticValue[0], closeTo(25, 0.5));
      final pr = e.params['progress']!;
      expect(pr.valueAt(4.68)[0], 0);
      expect(pr.valueAt(5.48)[0], 100);
      expect(pr.valueAt(5.0)[0], inExclusiveRange(0, 100));
    });

    test('light_door: the slit is a hairline, then narrow on the cut, then past the frame', () {
      final p = twoShots();
      run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'light_door', 'sound': false});
      final b = p.main.layerById('b')!;
      final door = b.masks.singleWhere((m) => m.id == 'b_trin_door');
      final size = door.props['size']!;
      final t0 = 5 - 1.2 * 0.45;
      expect(size.valueAt(t0)[0], lessThan(8));
      expect(size.valueAt(5.0)[0], closeTo(1920 * 0.16, 1));
      expect(size.valueAt(5 + 1.2 * 0.55)[0], greaterThan(1920));
      expect(p.main.layerById('tr_b_light'), isNotNull);
      expect(p.main.layerById('tr_b_edge_l'), isNotNull);
      expect(p.main.layerById('tr_b_edge_r'), isNotNull);
      final edge = p.main.layerById('tr_b_edge_r')!.prop(Props.position);
      expect(edge.valueAt(5.0)[0], closeTo(960 + 1920 * 0.08, 1), reason: 'edge rides the door');
    });

    test('cloud_clear: banks closed on the cut (hard cut under them), parted at both ends', () {
      final p = twoShots();
      run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'cloud_clear', 'sound': false, 'params': {'split': 'vertical'}});
      final a = p.main.layerById('a')!, b = p.main.layerById('b')!;
      expect(a.end, closeTo(5, 1e-6));
      expect(b.start, closeTo(5, 1e-6));
      final clouds = p.main.layerById('tr_b_clouds')!;
      final e = effectOf(clouds, 'cloud_bank');
      expect(e.params['axis']!.staticValue[0], 1);
      final open = e.params['open']!;
      expect(open.valueAt(5.0)[0], 0);
      expect(open.valueAt(5 - 1.6 * 0.45)[0], 100);
      expect(open.valueAt(5 + 1.6 * 0.55)[0], 100);
      expect(b.prop(Props.scale).valueAt(5.0)[0], closeTo(125, 1e-6), reason: 'descends onto the incoming');
    });

    test('paper_slide_stack: top sheet slides off a stack lying on a desk', () {
      final p = twoShots();
      run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'paper_slide_stack', 'sound': false});
      final c = p.main;
      final ia = c.indexOf('a'), ib = c.indexOf('b');
      final i1 = c.indexOf('tr_b_sheet1'), i2 = c.indexOf('tr_b_sheet2'), id = c.indexOf('tr_b_desk');
      expect(ia, lessThan(ib));
      expect(ib, lessThan(i1));
      expect(ib, lessThan(i2));
      expect(i1, lessThan(id));
      expect(i2, lessThan(id));
      final a = c.layerById('a')!;
      expect(a.end, greaterThan(5));
      expect(a.prop(Props.position).valueAt(a.end)[0], lessThan(0), reason: 'slid off to the left');
      expect(a.effects.any((e) => e.type == 'shadow'), isTrue);
      final b = c.layerById('b')!;
      expect(b.prop(Props.scale).valueAt(5.0)[0], closeTo(86, 1e-6));
      expect(b.prop(Props.scale).valueAt(5 + 1.3 * 0.45)[0], closeTo(100, 1e-6));
    });

    test('camera_whip_3d swivels real 3D layers (2D squash under a 3D camera)', () {
      final p = twoShots();
      run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'camera_whip_3d', 'sound': false});
      final a = p.main.layerById('a')!, b = p.main.layerById('b')!;
      expect(a.is3D && b.is3D, isTrue);
      expect(a.prop(Props.rotation).valueAt(5.0)[1], closeTo(-65, 1e-6));
      expect(b.prop(Props.rotation).valueAt(5.0)[1], closeTo(65, 1e-6));
      expect(b.prop(Props.rotation).valueAt(5.3)[1], closeTo(0, 1e-6));
      expect(a.end, closeTo(5 + 1 / 30, 1e-6));
      final q = twoShots();
      run(q, {'op': 'set_camera_mode', 'mode': '3d'});
      final r = run(q, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'camera_whip_3d', 'sound': false});
      expect(r.log.join(' '), contains('faked'));
      final qa = q.main.layerById('a')!;
      expect(qa.is3D, isFalse);
      expect(qa.prop(Props.scale).valueAt(5.0)[0], closeTo(45, 1e-6));
    });

    test('spin_zoom spins out and in on a hard cut', () {
      final p = twoShots();
      run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'spin_zoom', 'sound': false, 'params': {'spin': 'ccw'}});
      final a = p.main.layerById('a')!, b = p.main.layerById('b')!;
      expect(a.end, closeTo(5, 1e-6));
      expect(b.start, closeTo(5, 1e-6));
      expect(a.prop(Props.rotation).valueAt(5.0)[2], closeTo(-45, 1e-6));
      expect(b.prop(Props.rotation).valueAt(5.0)[2], closeTo(22.5, 1e-6));
      expect(b.prop(Props.rotation).valueAt(5.3)[2], closeTo(0, 1e-6));
      expect(a.prop(Props.scale).valueAt(5.0)[0], closeTo(250, 1e-6));
      expect(p.main.layerById('tr_b_spin_bg'), isNotNull);
    });

    test('seamless_push keeps the seam exact all the way', () {
      final p = twoShots();
      run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'seamless_push', 'sound': false, 'params': {'direction': 'left'}});
      final a = p.main.layerById('a')!, b = p.main.layerById('b')!;
      for (final t in [4.55, 4.8, 5.0, 5.2, 5.45]) {
        final ax = a.prop(Props.position).valueAt(t)[0], asx = a.prop(Props.scale).valueAt(t)[0] / 100;
        final bx = b.prop(Props.position).valueAt(t)[0], bsx = b.prop(Props.scale).valueAt(t)[0] / 100;
        expect(asx, closeTo(bsx, 1e-9), reason: 'same scale @$t');
        expect(ax + 960 * asx, closeTo(bx - 960 * bsx, 1e-6), reason: 'seam @$t');
      }
      expect(b.prop(Props.position).valueAt(5.5)[0], closeTo(960, 1e-6));
      expect(b.prop(Props.scale).valueAt(5.5)[0], closeTo(104, 1e-6));
    });

    test('tv_off_on collapses to a line and dot, then switches on', () {
      final p = twoShots();
      run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'tv_off_on', 'sound': false});
      final a = p.main.layerById('a')!, b = p.main.layerById('b')!;
      expect(a.end, closeTo(5, 1e-6));
      expect(b.start, closeTo(5, 1e-6));
      final pa = 4.55 + 0.45 * 0.55;
      expect(a.prop(Props.scale).valueAt(pa)[1], lessThan(1));
      expect(a.prop(Props.scale).valueAt(pa)[0], greaterThan(100));
      expect(a.prop(Props.scale).valueAt(5.0)[0], lessThan(1));
      expect(b.prop(Props.scale).valueAt(5.0)[0], lessThan(1));
      expect(b.prop(Props.scale).valueAt(5.45)[1], closeTo(100, 1e-6));
      expect(p.main.layerById('tr_b_beam'), isNotNull);
      expect(p.main.layerById('tr_b_crt'), isNotNull);
    });

    test('match_shape carries the region to the incoming region and opens a hole there', () {
      final p = twoShots();
      run(p, {
        'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'match_shape', 'sound': false,
        'params': {'from_point': [600, 400], 'to_point': [1300, 700], 'from_size': 300, 'to_size': 450},
      });
      final a = p.main.layerById('a')!;
      final pos = a.prop(Props.position).valueAt(5.0);
      expect(pos[0], closeTo(1300 + 360 * 1.5, 1e-6));
      expect(pos[1], closeTo(700 + 140 * 1.5, 1e-6));
      expect(a.prop(Props.scale).valueAt(5.0)[0], closeTo(150, 1e-6));
      final win = a.masks.singleWhere((m) => m.id == 'a_trout_shape');
      expect(win.shape, 'ellipse');
      expect(win.props['center']!.staticValue[0], closeTo(600, 1));
      expect(win.props['size']!.keyframes.length, 3);
      final dim = p.main.layerById('tr_b_dim')!;
      expect(p.main.indexOf('a'), lessThan(p.main.indexOf(dim.id)));
      expect(p.main.indexOf(dim.id), lessThan(p.main.indexOf('b')));
      final hole = dim.masks.single;
      expect(hole.invert, isTrue);
      expect(hole.props['center']!.staticValue, [1300, 700]);
      expect(hole.props['size']!.valueAt(4.9)[0], 0);
      expect(hole.props['size']!.valueAt(5.0)[0], closeTo(450, 1e-6));
    });

    test('re-applying replaces the helpers; bad params are readable errors', () {
      final p = twoShots();
      run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'paper_slide_stack', 'sound': false});
      final n = p.main.layers.length;
      run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'paper_slide_stack', 'sound': false});
      expect(p.main.layers.length, n);
      run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'brush_wipe', 'sound': false});
      expect(p.main.layerById('tr_b_desk'), isNull);
      final snap = ProjectSnapshot.take(p);
      expect(() => run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'bubble_mask', 'params': {'shape': 'star'}}),
          throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': 'match_shape', 'params': {'from_point': [1]}}),
          throwsA(isA<CommandError>()));
      expect(ProjectSnapshot.take(p), snap);
    });
  });

  group('geometry', () {
    const size = Size(400, 200);
    test('brush strokes cover the box at the end, nothing at the start, row by row in between', () {
      final full = BrushReveal.path(size, 1.0, 3, 0, 0.6, 7);
      for (final o in const [Offset(200, 100), Offset(3, 3), Offset(397, 197), Offset(3, 197), Offset(397, 3)]) {
        expect(full.contains(o), isTrue, reason: '$o');
      }
      expect(BrushReveal.path(size, 0.0, 3, 0, 0.6, 7).contains(const Offset(200, 100)), isFalse);
      final mid = BrushReveal.path(size, 0.3, 3, 0, 0.6, 7);
      expect(mid.contains(const Offset(20, 33)), isTrue, reason: 'first stroke under way');
      expect(mid.contains(const Offset(390, 33)), isFalse, reason: 'its head has not arrived');
      expect(mid.contains(const Offset(200, 190)), isFalse, reason: 'last stroke not started');
    });

    test('circle and bubble grow from their point and cover the box at the end', () {
      final half = ShapeReveal.path(size, 0.5, 0, 0.5, 0.5, 0);
      expect(half.contains(const Offset(200, 100)), isTrue);
      expect(half.contains(const Offset(2, 2)), isFalse);
      for (final kind in [0, 1]) {
        final full = ShapeReveal.path(size, 1.0, kind, 0.3, 0.7, 120);
        for (final o in const [Offset(1, 1), Offset(399, 1), Offset(1, 199), Offset(399, 199)]) {
          expect(full.contains(o), isTrue, reason: 'kind $kind $o');
        }
      }
      final small = ShapeReveal.path(size, 0.2, 1, 0.5, 0.5, 90);
      expect(small.contains(const Offset(200, 100)), isTrue);
      expect(small.getBounds().bottom, greaterThan(100 + ShapeReveal.far(size, const Offset(200, 100)) * 0.2 * 1.16 * 0.9 + 1),
          reason: 'the tail points down');
    });

    test('cloud banks overlap when closed and leave the frame when open', () {
      expect(CloudBankPainter.innerEdge(1000, 0, -1), greaterThan(CloudBankPainter.innerEdge(1000, 0, 1)));
      expect(CloudBankPainter.innerEdge(1000, 1, -1), lessThan(0));
      expect(CloudBankPainter.innerEdge(1000, 1, 1), greaterThan(1000));
    });
  });

  group('render', () {
    Future<List<int>> pixels(WidgetTester tester, Project p, double t, List<List<int>> at) async {
      final key = GlobalKey();
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: RepaintBoundary(key: key, child: CompositionCanvas(project: p, time: t))),
      ));
      expect(tester.takeException(), isNull);
      final out = <int>[];
      await tester.runAsync(() async {
        final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await ro.toImage();
        final bd = (await img.toByteData())!;
        for (final xy in at) {
          final i = (xy[1] * img.width + xy[0]) * 4;
          out.add((bd.getUint8(i + 3) << 24) | (bd.getUint8(i) << 16) | (bd.getUint8(i + 1) << 8) | bd.getUint8(i + 2));
        }
        img.dispose();
      });
      return out;
    }

    Project small(String effect, Map<String, dynamic> params) {
      final p = newProject(w: 200, h: 100);
      run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'red', 'color': '#FF0000', 'start': 0, 'duration': 5});
      run(p, {'op': 'add_effect', 'layer': 'red', 'effect': effect, 'id': 'e', 'params': params});
      return p;
    }

    testWidgets('brush_reveal hides at 0 and shows at 100', (tester) async {
      expect((await pixels(tester, small('brush_reveal', {'progress': 100}), 1, [[100, 50]]))[0], 0xFFFF0000);
      final px = await pixels(tester, small('brush_reveal', {'progress': 0}), 1, [[100, 50]]);
      expect((px[0] >> 16) & 0xFF, lessThan(40));
    });

    testWidgets('shape_reveal shows the centre first, not the corner', (tester) async {
      final px = await pixels(tester, small('shape_reveal', {'progress': 30, 'kind': 'circle'}), 1, [[100, 50], [2, 2]]);
      expect(px[0], 0xFFFF0000);
      expect((px[1] >> 16) & 0xFF, lessThan(40));
    });

    testWidgets('a closed cloud_bank covers the middle of the frame', (tester) async {
      final px = await pixels(tester, small('cloud_bank', {'open': 0}), 1, [[100, 50]]);
      expect((px[0] >> 8) & 0xFF, greaterThan(150), reason: 'cloud, not red');
      expect(px[0] & 0xFF, greaterThan(150));
    });

    testWidgets('every v4 transition paints at several moments without errors', (tester) async {
      for (final type in v4Types) {
        final p = twoShots(w: 320, h: 180);
        run(p, {'op': 'transition', 'from': 'a', 'to': 'b', 'type': type, 'sound': false});
        for (final draft in [false, true]) {
          for (final t in [4.5, 4.8, 5.0, 5.2, 5.6]) {
            await tester.pumpWidget(Directionality(
              textDirection: TextDirection.ltr,
              child: FittedBox(child: CompositionCanvas(project: p, time: t, draft: draft)),
            ));
            expect(tester.takeException(), isNull, reason: '$type @$t draft=$draft');
          }
        }
      }
    });
  });
}
