// v4-looks: colour / texture / layer-style effects (curves, color_keep, tv_scan,
// dust_scratches, halftone, burnt_edges, inner_shadow, bevel), saved + built-in
// looks, apply_look_to_below, shape repeater + stroke taper, add_overlay.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/ai/command_spec.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/commands/looks_commands.dart';
import 'package:motionai/core/engine/looks_math.dart';
import 'package:motionai/core/model/effects_catalog.dart';
import 'package:motionai/core/model/layer.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';
import 'package:motionai/ui/preview/fx/layer_cache.dart';

Project project() => Project(id: 'p', name: 'Looks', main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 10));

CommandResult run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

Map<String, dynamic> solid(String id, {double start = 0, double duration = 5, int index = 0}) => {
      'op': 'add_layer', 'type': 'solid', 'id': id, 'color': '#C04030', 'width': 400, 'height': 300, 'position': [960, 540],
      'start': start, 'duration': duration, 'index': index,
    };

void main() {
  group('catalog', () {
    test('every look effect exists, is documented and cached correctly', () {
      for (final t in LooksMath.types) {
        final d = EffectsCatalog.byType(t);
        expect(d, isNotNull, reason: t);
        expect(EffectsCatalog.categories, contains(d!.category), reason: t);
        expect(commandSpec, contains(t), reason: t);
        expect(EffectsCatalog.create(t, 'x').params, isNotEmpty, reason: t);
      }
      for (final t in LooksMath.paramFx) {
        expect(LayerSig.paramDriven, contains(t));
      }
      expect(LayerSig.paramDriven.contains('tv_scan'), isFalse, reason: 'the roll bar moves');
      expect(LayerSig.paramDriven.contains('dust_scratches'), isFalse, reason: 'dust changes every film frame');
      for (final op in LooksCommands.ops) {
        expect(EditCommands.ops, contains(op));
        expect(commandSpec, contains(op), reason: op);
      }
      for (final k in [...LooksCommands.overlayKinds, ...LooksCommands.builtins.keys, 'taper']) {
        expect(commandSpec, contains(k), reason: k);
      }
    });

    test('built-in looks only use real effects and params', () {
      expect(LooksCommands.builtins.length, 8);
      for (final entry in LooksCommands.builtins.entries) {
        for (final (type, params) in entry.value) {
          final def = EffectsCatalog.byType(type);
          expect(def, isNotNull, reason: '${entry.key}: $type');
          for (final k in params.keys) {
            final pd = EffectsCatalog.paramDef(type, k);
            expect(pd, isNotNull, reason: '${entry.key}: $type.$k');
            expect(params[k]!.length, pd!.defaultValue.length, reason: '${entry.key}: $type.$k');
          }
        }
      }
    });
  });

  group('maths', () {
    test('curves: identity, monotone S, LUT and ramp sum agree', () {
      const id = [0.0, 25.0, 50.0, 75.0, 100.0];
      for (final x in [0.0, 0.1, 0.33, 0.5, 0.9, 1.0]) {
        expect(LooksMath.curveAt(id, x), closeTo(x, 1e-9));
      }
      const s = [0.0, 15.0, 50.0, 85.0, 100.0];
      expect(LooksMath.curveAt(s, 0.25), closeTo(0.15, 1e-9));
      expect(LooksMath.curveAt(s, 0.5), closeTo(0.5, 1e-9));
      var prev = -1.0;
      for (int i = 0; i <= 100; i++) {
        final v = LooksMath.curveAt(s, i / 100);
        expect(v, greaterThanOrEqualTo(prev - 1e-12));
        prev = v;
      }
      final ident = [for (int c = 0; c < 3; c++) LooksMath.curveLut(id, id)];
      expect(LooksMath.curvesAreIdentity(ident), isTrue);
      final sLuts = [LooksMath.curveLut(s, id), LooksMath.curveLut(id, id), LooksMath.curveLut(id, s, amount: 0.5)];
      expect(LooksMath.curvesAreIdentity(sLuts), isFalse);
      expect(sLuts[0].length, LooksMath.curveSegments + 1);
      for (int c = 0; c < 3; c++) {
        for (int k = 0; k <= LooksMath.curveSegments; k++) {
          expect(LooksMath.curveSum(sLuts, c, k / LooksMath.curveSegments), closeTo(sLuts[c][k], 1e-9));
        }
      }
      // amount 0 = straight line
      final none = LooksMath.curveLut(s, s, amount: 0);
      for (int k = 0; k < none.length; k++) {
        expect(none[k], closeTo(k / LooksMath.curveSegments, 1e-9));
      }
      expect(LooksMath.curveRampMatrix(2, 8)[4], -510);
      expect(LooksMath.curveRiseMatrix(sLuts, 0)[4], closeTo(sLuts[0][0] * 255, 1e-9));
    });

    test('color_keep keeps the key hue, drops other hues and greys', () {
      const red = [214.0, 30.0, 36.0];
      double m(List<double> px) => LooksMath.keepMask(px, red, 28, 35);
      expect(m([220, 20, 20]), closeTo(1, 1e-9));
      expect(m([180, 40, 60]), greaterThan(0.9)); // crimson
      expect(m([30, 200, 40]), 0);
      expect(m([30, 60, 220]), 0);
      expect(m([128, 128, 128]), 0);
      expect(m([255, 255, 255]), 0);
      expect(m([230, 200, 40]), 0, reason: 'yellow is outside 28°');
      final (d, e) = LooksMath.hueBasis(red);
      expect(d.reduce((a, b) => a + b), closeTo(0, 1e-9));
      expect(e.reduce((a, b) => a + b), closeTo(0, 1e-9));
      expect(d[0] * e[0] + d[1] * e[1] + d[2] * e[2], closeTo(0, 1e-9));
    });

    test('burnt outline stays inside the box, is stable and eats inward', () {
      final a = LooksMath.burntOutline(800, 600, 50, 60, 7);
      final b = LooksMath.burntOutline(800, 600, 50, 60, 7);
      expect(a, b);
      expect(a.length, greaterThan(96));
      final depth = LooksMath.burntDepth(800, 600, 50);
      expect(depth, closeTo(42, 1e-9));
      for (int i = 0; i + 1 < a.length; i += 2) {
        expect(a[i], inInclusiveRange(0, 800));
        expect(a[i + 1], inInclusiveRange(0, 600));
      }
      expect(LooksMath.burntOutline(800, 600, 0, 60, 7), [0, 0, 800, 0, 800, 600, 0, 600]);
      expect(LooksMath.burntOutline(800, 600, 50, 60, 8), isNot(a));
    });

    test('repeater steps, opacity ramp, taper and film frames', () {
      expect(LooksMath.repeaterStep(0, [50, 0], 30, 90), (0.0, 0.0, 0.0, 1.0));
      final (x3, y3, r3, k3) = LooksMath.repeaterStep(3, [10, 0], 0, 50);
      expect(x3, closeTo(10 + 5 + 2.5, 1e-9));
      expect(y3, closeTo(0, 1e-9));
      expect(r3, 0);
      expect(k3, closeTo(0.125, 1e-9));
      final (x2, y2, _, _) = LooksMath.repeaterStep(2, [10, 0], 90, 100);
      expect(x2, closeTo(10, 1e-9));
      expect(y2, closeTo(10, 1e-9));
      expect(LooksMath.repeaterOpacity(0, 5, 20), 1);
      expect(LooksMath.repeaterOpacity(4, 5, 20), closeTo(0.2, 1e-9));
      expect(LooksMath.taperAt(0.5, 30, 30), 1);
      expect(LooksMath.taperAt(0, 30, 30), closeTo(0.04, 1e-9));
      expect(LooksMath.taperAt(1, 0, 30), closeTo(0.04, 1e-9));
      expect(LooksMath.taperAt(0, 0, 30), 1);
      expect(LooksMath.filmFrame(1.01, 12), 12);
      expect(LooksMath.halftoneCutMatrix(100, 20)[0], greaterThan(LooksMath.halftoneCutMatrix(0, 20)[0]));
    });
  });

  group('looks', () {
    test('save_look / apply_look / list_looks / delete_look', () {
      final p = project();
      run(p, solid('a', start: 2));
      run(p, {'op': 'add_effect', 'layer': 'a', 'effect': 'curves', 'params': {'master': [0, 20, 50, 80, 100]}});
      run(p, {'op': 'add_effect', 'layer': 'a', 'effect': 'grain', 'id': 'g'});
      run(p, {'op': 'set_effect_param', 'layer': 'a', 'effect': 'g', 'param': 'amount', 'value': 10, 'time': 2});
      run(p, {'op': 'set_effect_param', 'layer': 'a', 'effect': 'g', 'param': 'amount', 'value': 40, 'time': 3});
      run(p, {'op': 'save_look', 'name': 'mine', 'from': 'a'});
      expect(p.looks.keys, ['mine']);
      final saved = (p.looks['mine'] as Map)['effects'] as List;
      expect(saved.length, 2);

      run(p, solid('b', start: 5));
      run(p, {'op': 'add_effect', 'layer': 'b', 'effect': 'grain'});
      run(p, {'op': 'apply_look', 'name': 'mine', 'layers': ['b']});
      final b = p.main.requireLayer('b');
      expect(b.effects.where((e) => e.type == 'grain').length, 1, reason: 'same-type effects replaced');
      final g = b.effects.firstWhere((e) => e.type == 'grain');
      expect(g.params['amount']!.keyframes.map((k) => k.time), [5, 6], reason: 'keyframes follow the layer start');
      expect(g.id, isNot('g'));

      final r = run(p, {'op': 'list_looks'});
      final listed = jsonDecode(r.log.single) as Map;
      expect(listed['saved'], ['mine']);
      expect((listed['builtin'] as List).length, 8);

      expect(() => run(p, {'op': 'save_look', 'name': 'red_alert', 'from': 'a'}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'apply_look', 'name': 'nope'}), throwsA(isA<CommandError>()));

      // saved looks survive JSON and are restored when a batch fails
      final back = Project.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
      expect(back.looks.keys, ['mine']);
      expect(() => run(p, {'op': 'batch', 'commands': [{'op': 'delete_look', 'name': 'mine'}, {'op': 'nope'}]}), throwsA(isA<CommandError>()));
      expect(p.looks.keys, ['mine']);
      run(p, {'op': 'delete_look', 'name': 'mine'});
      expect(p.looks, isEmpty);
    });

    test('a built-in look without layers is a full-frame adjustment layer at the top', () {
      final p = project();
      run(p, solid('a'));
      run(p, {'op': 'apply_look', 'name': 'red_alert', 'amount': 80});
      expect(p.main.layers.first.id, 'look_red_alert');
      final l = p.main.layers.first;
      expect(l.adjustment, isTrue);
      expect(l.width, 1920);
      expect(l.prop(Props.opacity).staticValue, [80]);
      expect(l.effects.first.type, 'color_keep');
      run(p, {'op': 'apply_look', 'name': 'red_alert'});
      expect(p.main.layers.where((x) => x.id == 'look_red_alert').length, 1, reason: 'applying again replaces it');
      for (final name in LooksCommands.builtins.keys) {
        run(p, {'op': 'apply_look', 'name': name});
      }
      expect(p.main.layers.where((x) => x.adjustment).length, 8);
    });

    test('apply_look_to_below copies effects onto overlapping layers below', () {
      final p = project();
      run(p, solid('late', start: 6, duration: 2));
      run(p, solid('low', start: 0, duration: 5));
      run(p, solid('top', start: 1, duration: 3));
      run(p, {'op': 'add_effect', 'layer': 'top', 'effect': 'halftone'});
      run(p, {'op': 'add_effect', 'layer': 'top', 'effect': 'bevel'});
      run(p, {'op': 'apply_look_to_below', 'layer': 'top', 'remove': true});
      expect(p.main.layerById('top'), isNull);
      expect(p.main.requireLayer('low').effects.map((e) => e.type), ['halftone', 'bevel']);
      expect(p.main.requireLayer('late').effects, isEmpty, reason: 'not on screen with it');
      expect(() => run(p, {'op': 'apply_look_to_below', 'layer': 'low'}), throwsA(isA<CommandError>()));
    });
  });

  group('shapes', () {
    test('repeater makes staggered copies under the original; re-run replaces them', () {
      final p = project();
      run(p, solid('a'));
      final a = p.main.requireLayer('a');
      a.prop(Props.position).staticValue = [500, 500, 0];
      run(p, {'op': 'repeater', 'layer': 'a', 'copies': 4, 'offset': [50, 0], 'scale': 90, 'opacity_end': 40, 'rotation': 0, 'stagger': 0.1});
      expect(p.main.layers.map((l) => l.id).toList(), ['a', 'a_rep1', 'a_rep2', 'a_rep3']);
      final r3 = p.main.requireLayer('a_rep3');
      expect(r3.prop(Props.position).staticValue[0], closeTo(500 + 50 + 45 + 40.5, 1e-9));
      expect(r3.prop(Props.scale).staticValue[0], closeTo(72.9, 1e-9));
      expect(r3.prop(Props.opacity).staticValue[0], closeTo(40, 1e-9));
      expect(r3.start, closeTo(0.3, 1e-9));
      run(p, {'op': 'repeater', 'layer': 'a', 'copies': 2});
      expect(p.main.layers.map((l) => l.id).toList(), ['a', 'a_rep1']);
    });

    test('stroke taper is stored, survives JSON and can be removed', () {
      final p = project();
      run(p, {
        'op': 'add_layer', 'type': 'shape', 'id': 's', 'kind': 'line', 'points': [[100, 100], [900, 400]],
        'stroke': '#FFFFFF', 'stroke_width': 10, 'taper': [30, 60],
      });
      final sh = p.main.requireLayer('s').shape!;
      expect(sh.taper, [30, 60]);
      expect(ShapeData.fromJson(jsonDecode(jsonEncode(sh.toJson())) as Map<String, dynamic>).taper, [30, 60]);
      run(p, {'op': 'update_layer', 'layer': 's', 'taper': 20});
      expect(sh.taper, [20, 20]);
      run(p, {'op': 'update_layer', 'layer': 's', 'taper': 'none'});
      expect(sh.taper, isEmpty);
      expect(() => run(p, {'op': 'update_layer', 'layer': 's', 'taper': 'x'}), throwsA(isA<CommandError>()));
    });
  });

  group('overlays', () {
    test('every overlay kind builds a full-frame top layer with a fade', () {
      for (final kind in LooksCommands.overlayKinds) {
        final p = project();
        run(p, solid('a'));
        run(p, {'op': 'add_overlay', 'kind': kind, 'start': 1, 'duration': 4});
        final l = p.main.layers.first;
        expect(l.id, 'overlay_$kind', reason: kind);
        expect(l.width, 1920);
        expect(l.effects, isNotEmpty, reason: kind);
        expect(l.prop(Props.opacity).keyframes.length, 4, reason: kind);
        expect(l.adjustment, kind == 'vhs', reason: kind);
      }
      final p = project();
      run(p, {'op': 'add_overlay', 'kind': 'embers', 'blend': 'screen', 'fade': 0});
      expect(p.main.layers.first.blendMode, 'screen');
      expect(p.main.layers.first.prop(Props.opacity).keyframes, isEmpty);
      run(p, {'op': 'add_overlay', 'kind': 'cloud_clear', 'duration': 3});
      final clouds = p.main.layers.first.effectById('overlay_cloud_clear_clouds')!;
      expect(clouds.params['amount']!.valueAt(3)[0], 0);
      expect(() => run(p, {'op': 'add_overlay', 'kind': 'lasers'}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'add_overlay', 'kind': 'bokeh', 'blend': 'weird'}), throwsA(isA<CommandError>()));
    });
  });

  testWidgets('every look effect, built-in look, overlay and taper paints without errors', (tester) async {
    final p = project();
    run(p, solid('bg', duration: 10));
    run(p, {'op': 'add_layer', 'type': 'text', 'id': 't', 'text': 'ARCHIVE', 'start': 0, 'duration': 10});
    run(p, {
      'op': 'add_layer', 'type': 'shape', 'id': 's', 'kind': 'path', 'points': [[100, 900], [500, 700], [900, 950]], 'smooth': true,
      'stroke': '#FFD400', 'stroke_width': 14, 'taper': [40, 40], 'start': 0, 'duration': 10,
    });
    for (final t in LooksMath.types) {
      run(p, {'op': 'add_effect', 'layer': 'bg', 'effect': t});
      run(p, {'op': 'add_effect', 'layer': 't', 'effect': t});
    }
    run(p, {'op': 'repeater', 'layer': 's', 'copies': 3, 'offset': [0, -40]});
    Future<void> pump(double time, {bool draft = false}) async {
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: FittedBox(child: CompositionCanvas(project: p, time: time, draft: draft))),
      ));
      expect(tester.takeException(), isNull);
    }

    await pump(1.2);
    await pump(1.25, draft: true);
    for (final name in LooksCommands.builtins.keys) {
      run(p, {'op': 'apply_look', 'name': name});
    }
    for (final kind in LooksCommands.overlayKinds) {
      run(p, {'op': 'add_overlay', 'kind': kind});
    }
    await pump(2);
  });
}
