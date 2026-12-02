// v4-anim: property modifiers (wiggle / loop / time / link), ease presets,
// apply_ease, stagger_keys, markers, snap_to_markers and speed_ramp.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/ai/command_spec.dart';
import 'package:motionai/core/commands/anim_commands.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/engine/evaluator.dart';
import 'package:motionai/core/model/anim_modifiers.dart';
import 'package:motionai/core/model/anim_prop.dart';
import 'package:motionai/core/model/ease_presets.dart';
import 'package:motionai/core/model/easing.dart';
import 'package:motionai/core/model/layer.dart';
import 'package:motionai/core/model/project.dart';

Project project() {
  final p = Project(id: 'p', name: 'Anim', main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 10));
  p.media['v'] = MediaAsset(id: 'v', type: MediaType.video, path: '/tmp/v.mp4', name: 'clip', width: 1920, height: 1080, duration: 20);
  return p;
}

CommandResult run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

void solid(Project p, String id, {double start = 0, double duration = 10}) =>
    run(p, {'op': 'add_layer', 'type': 'solid', 'id': id, 'start': start, 'duration': duration, 'width': 200, 'height': 200});

void key(Project p, String id, String prop, double t, dynamic v, {String? ease}) =>
    run(p, {'op': 'set_keyframe', 'target': id, 'prop': prop, 'time': t, 'value': v, if (ease != null) 'ease': ease});

Project roundTrip(Project p) => Project.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);

void main() {
  group('modifiers: core stays the same without them', () {
    test('valueAt == baseValueAt and JSON has no "m" key', () {
      final a = AnimProp([0, 0, 0]);
      a.setKeyframe(0, [0, 0, 0], easing: Easing.linear);
      a.setKeyframe(2, [100, 50, 0], easing: Easing.linear);
      for (final t in [-1.0, 0.0, 0.5, 1.0, 2.0, 3.0]) {
        expect(a.valueAt(t), a.baseValueAt(t));
      }
      expect(a.valueAt(1)[0], closeTo(50, 1e-9));
      expect(a.toJson().containsKey('m'), isFalse);
      expect(a.hasModifiers, isFalse);
      // An old project (no "m") loads as before.
      final b = AnimProp.fromJson({'v': [1.0, 2.0]});
      expect(b.modifiers, isNull);
      expect(b.valueAt(5), [1.0, 2.0]);
    });

    test('unknown modifier types in a file are skipped', () {
      final b = AnimProp.fromJson({
        'v': [1.0],
        'm': [
          {'type': 'from_the_future', 'x': 1},
          {'type': 'wiggle', 'freq': 2, 'amp': [5]},
        ],
      });
      expect(b.modifiers!.length, 1);
      expect(b.modifiers!.first.type, 'wiggle');
    });
  });

  group('wiggle', () {
    test('is deterministic, bounded, smooth and seeded', () {
      final p = project();
      solid(p, 'a');
      run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'position', 'type': 'wiggle', 'freq': 2, 'amp': 20, 'seed': 3});
      final pos = p.main.requireLayer('a').prop(Props.position);
      final base = pos.baseValueAt(0);
      var moved = false;
      for (double t = 0; t < 10; t += 0.137) {
        final v = pos.valueAt(t);
        expect(v, pos.valueAt(t)); // same time, same value
        for (int i = 0; i < 3; i++) {
          expect((v[i] - base[i]).abs(), lessThan(20 * 1.6));
        }
        if ((v[0] - base[0]).abs() > 2) moved = true;
        // No jumps from one frame to the next.
        final n = pos.valueAt(t + 1 / 30);
        expect((n[0] - v[0]).abs(), lessThan(12));
      }
      expect(moved, isTrue);
      // x and y do not move together.
      final v1 = pos.valueAt(1.23);
      expect(v1[0] - base[0], isNot(closeTo(v1[1] - base[1], 1e-6)));
      // Another seed is another motion; the saved project plays the same one.
      final same = roundTrip(p).main.requireLayer('a').prop(Props.position).valueAt(1.23);
      expect(same[0], closeTo(v1[0], 1e-9));
      run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'position', 'type': 'wiggle', 'seed': 4});
      final m = pos.modifier('wiggle')!;
      expect(m.freq, 2); // kept from before
      expect(m.amp, [20.0]);
      expect(pos.valueAt(1.23)[0], isNot(closeTo(v1[0], 1e-6)));
    });

    test('"position.y" wiggles one axis; noise is about -1..1', () {
      final p = project();
      solid(p, 'a');
      run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'position.y', 'type': 'wiggle', 'amp': 30});
      final pos = p.main.requireLayer('a').prop(Props.position);
      expect(pos.modifier('wiggle')!.amp, [0.0, 30.0, 0.0]);
      final base = pos.baseValueAt(0);
      for (double t = 0.1; t < 5; t += 0.31) {
        expect(pos.valueAt(t)[0], base[0]);
        expect(pos.valueAt(t)[2], base[2]);
      }
      for (double x = -20; x < 20; x += 0.173) {
        expect(PropModifiers.noise(x, 7, 3).abs(), lessThan(1.6));
        expect(PropModifiers.noise(x, 7, 3), PropModifiers.noise(x, 7, 3));
      }
    });

    test('works on the camera and on effect params; bad input is rejected', () {
      final p = project();
      solid(p, 'a');
      run(p, {'op': 'add_effect', 'layer': 'a', 'effect': 'blur', 'id': 'b1'});
      run(p, {'op': 'set_modifier', 'target': 'a', 'effect': 'b1', 'prop': 'amount', 'type': 'wiggle', 'amp': 4});
      expect(p.main.requireLayer('a').effectById('b1')!.params['amount']!.hasModifiers, isTrue);
      run(p, {'op': 'set_modifier', 'target': 'camera', 'prop': 'pan', 'type': 'wiggle', 'amp': 6, 'freq': 0.6});
      expect(p.main.camera.props['pan']!.hasModifiers, isTrue);
      expect(() => run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'position', 'type': 'shake'}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'nope', 'type': 'wiggle'}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'position', 'type': 'wiggle', 'freq': 0}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'set_modifier', 'target': 'zz', 'prop': 'position', 'type': 'wiggle'}), throwsA(isA<CommandError>()));
    });
  });

  group('loop and time', () {
    Project withKeys() {
      final p = project();
      solid(p, 'a');
      key(p, 'a', 'rotation', 1, [0, 0, 0], ease: 'linear');
      key(p, 'a', 'rotation', 3, [0, 0, 90], ease: 'linear');
      return p;
    }

    test('cycle, pingpong, offset, continue after the last key', () {
      final p = withKeys();
      final rot = p.main.requireLayer('a').prop(Props.rotation);
      run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'rotation', 'type': 'loop', 'mode': 'cycle'});
      expect(rot.valueAt(2)[2], closeTo(45, 1e-6)); // inside the keys: unchanged
      expect(rot.valueAt(0)[2], closeTo(0, 1e-6)); // before: holds (direction out)
      expect(rot.valueAt(3.5)[2], closeTo(22.5, 1e-6));
      expect(rot.valueAt(6)[2], closeTo(45, 1e-6));
      run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'rotation', 'type': 'loop', 'mode': 'pingpong'});
      expect(rot.valueAt(3.5)[2], closeTo(67.5, 1e-6));
      expect(rot.valueAt(5.5)[2], closeTo(22.5, 1e-6));
      run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'rotation', 'type': 'loop', 'mode': 'offset'});
      expect(rot.valueAt(3.5)[2], closeTo(112.5, 1e-6));
      expect(rot.valueAt(6)[2], closeTo(225, 1e-6));
      run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'rotation', 'type': 'loop', 'mode': 'continue'});
      expect(rot.valueAt(4)[2], closeTo(135, 1e-3)); // 45°/s carries on
      expect(rot.modifiers!.length, 1); // one loop modifier, replaced each time
      expect(() => run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'rotation', 'type': 'loop', 'mode': 'spin'}),
          throwsA(isA<CommandError>()));
    });

    test('direction in / both loops before the first key', () {
      final p = withKeys();
      final rot = p.main.requireLayer('a').prop(Props.rotation);
      run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'rotation', 'type': 'loop', 'mode': 'cycle', 'direction': 'both'});
      expect(rot.valueAt(0.5)[2], closeTo(67.5, 1e-6));
      expect(rot.valueAt(3.5)[2], closeTo(22.5, 1e-6));
      run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'rotation', 'type': 'loop', 'mode': 'cycle', 'direction': 'in'});
      expect(rot.valueAt(5)[2], closeTo(90, 1e-6));
    });

    test('time rate and delay re-time the keys; survives save / load', () {
      final p = withKeys();
      run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'rotation', 'type': 'time', 'rate': 0.5, 'delay': 1});
      final rot = roundTrip(p).main.requireLayer('a').prop(Props.rotation);
      expect(rot.valueAt(2)[2], closeTo(0, 1e-6)); // starts 1 s late
      expect(rot.valueAt(4)[2], closeTo(45, 1e-6)); // half speed
      expect(rot.valueAt(6)[2], closeTo(90, 1e-6));
      expect(rot.modifier('time')!.rate, 0.5);
    });

    test('clear_modifier by type, by prop and for the whole layer; clear_keyframes never bakes', () {
      final p = withKeys();
      final l = p.main.requireLayer('a');
      run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'rotation', 'type': 'loop'});
      run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'rotation', 'type': 'wiggle', 'amp': 50});
      run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'opacity', 'type': 'wiggle', 'amp': 5});
      run(p, {'op': 'clear_modifier', 'target': 'a', 'prop': 'rotation', 'type': 'loop'});
      expect(l.prop(Props.rotation).modifier('loop'), isNull);
      expect(l.prop(Props.rotation).modifier('wiggle'), isNotNull);
      run(p, {'op': 'clear_keyframes', 'target': 'a', 'prop': 'rotation', 'time': 3});
      expect(l.prop(Props.rotation).staticValue[2], closeTo(90, 1e-9)); // not the wiggled value
      run(p, {'op': 'clear_modifier', 'target': 'a'});
      expect(l.prop(Props.rotation).modifiers, isNull);
      expect(l.prop(Props.opacity).modifiers, isNull);
      expect(l.copy(newId: 'b').prop(Props.opacity).modifiers, isNull);
    });
  });

  group('link', () {
    test('follows another layer with scale, offset and delay', () {
      final p = project();
      solid(p, 'hero');
      solid(p, 'shadow');
      key(p, 'hero', 'position', 0, [100, 100, 0], ease: 'linear');
      key(p, 'hero', 'position', 2, [300, 500, 0], ease: 'linear');
      run(p, {
        'op': 'set_modifier', 'target': 'shadow', 'prop': 'position', 'type': 'link',
        'layer': 'hero', 'offset': [10, 20, 0], 'delay': 0.5,
      });
      final sh = p.main.requireLayer('shadow').prop(Props.position);
      expect(sh.valueAt(1.5)[0], closeTo(200 + 10, 1e-6)); // hero at 1.0
      expect(sh.valueAt(1.5)[1], closeTo(300 + 20, 1e-6));
      // The evaluator uses it.
      final items = Evaluator.evaluate(p.main, 1.5);
      expect(items.length, 2);
      // A copy of the project (undo, save / load) re-binds on the next command or frame.
      final q = roundTrip(p);
      final sh2 = q.main.requireLayer('shadow').prop(Props.position);
      expect(sh2.modifier('link')!.source, isNull);
      Evaluator.evaluate(q.main, 0);
      expect(sh2.valueAt(1.5)[0], closeTo(210, 1e-6));
    });

    test('component source, scale and add', () {
      final p = project();
      solid(p, 'hero');
      solid(p, 'dot');
      key(p, 'hero', 'position', 0, [0, 0, 0], ease: 'linear');
      key(p, 'hero', 'position', 2, [200, 400, 0], ease: 'linear');
      run(p, {
        'op': 'set_modifier', 'target': 'dot', 'prop': 'opacity', 'type': 'link',
        'link': {'layer': 'hero', 'prop': 'position.y', 'scale': 0.25},
      });
      expect(p.main.requireLayer('dot').prop(Props.opacity).valueAt(1)[0], closeTo(50, 1e-6));
      run(p, {
        'op': 'set_modifier', 'target': 'dot', 'prop': 'rotation', 'type': 'link',
        'layer': 'hero', 'source_prop': 'position.x', 'scale': -1, 'add': true,
      });
      run(p, {'op': 'set_property', 'target': 'dot', 'prop': 'rotation', 'value': [0, 0, 5]});
      final rot = p.main.requireLayer('dot').prop(Props.rotation).valueAt(1);
      expect(rot[2], closeTo(5 - 100, 1e-6));
    });

    test('cycles and bad sources are rejected; a removed source falls back', () {
      final p = project();
      solid(p, 'a');
      solid(p, 'b');
      solid(p, 'c');
      run(p, {'op': 'set_modifier', 'target': 'b', 'prop': 'position', 'type': 'link', 'layer': 'a'});
      run(p, {'op': 'set_modifier', 'target': 'c', 'prop': 'position', 'type': 'link', 'layer': 'b'});
      expect(() => run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'position', 'type': 'link', 'layer': 'c'}),
          throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'position', 'type': 'link', 'layer': 'a'}),
          throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'position', 'type': 'link', 'layer': 'nobody'}),
          throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'set_modifier', 'target': 'a', 'prop': 'position', 'type': 'link', 'layer': 'b', 'source_prop': 'nope'}),
          throwsA(isA<CommandError>()));
      expect(p.main.requireLayer('a').prop(Props.position).modifiers, isNull); // failed commands left nothing
      // A hand-made loop (edited file) cannot hang the evaluator.
      final pa = p.main.requireLayer('a').prop(Props.position);
      pa.setModifier(PropModifier('link', linkLayer: 'c', linkProp: 'position'));
      Evaluator.evaluate(p.main, 1);
      expect(pa.valueAt(1).length, 3);
      pa.clearModifiers();
      // Source layer removed: the follower keeps its own value.
      run(p, {'op': 'set_property', 'target': 'b', 'prop': 'position', 'value': [7, 8, 0]});
      run(p, {'op': 'remove_layer', 'layer': 'a'});
      expect(p.main.requireLayer('b').prop(Props.position).valueAt(1), [7.0, 8.0, 0.0]);
    });
  });

  group('ease presets', () {
    test('names parse everywhere an ease is parsed and save as a bezier', () {
      for (final name in EasePresets.names) {
        final e = Easing.parse(name);
        expect(e.type, EaseType.bezier, reason: name);
        expect(e.transform(0), 0);
        expect(e.transform(1), 1);
        expect(e.transform(0.5).isFinite, isTrue);
        expect(commandSpec, contains(name), reason: name);
      }
      expect(EasePresets.names, containsAll(['smooth_out', 'snap', 'overshoot_soft', 'anticipate', 'expo_out', 'expo_in_out', 'back_out_soft']));
      expect(Easing.parse('expoOut').x1, Easing.parse('expo_out').x1);
      expect(Easing.fromJson({'type': 'snap'}).type, EaseType.bezier);
      expect(Easing.parse('ease_in').type, EaseType.easeIn); // old names untouched
      expect(Easing.parse('back').type, EaseType.back);
      expect(() => Easing.parse('wobble'), throwsFormatException);
      // overshoot goes past 1, anticipate dips below 0
      var over = 0.0, under = 0.0;
      for (double t = 0.02; t < 1; t += 0.02) {
        if (Easing.parse('overshoot_soft').transform(t) > over) over = Easing.parse('overshoot_soft').transform(t);
        if (Easing.parse('anticipate').transform(t) < under) under = Easing.parse('anticipate').transform(t);
      }
      expect(over, greaterThan(1.0));
      expect(under, lessThan(0.0));

      final p = project();
      solid(p, 'a');
      key(p, 'a', 'opacity', 0, 0, ease: 'expo_out');
      key(p, 'a', 'opacity', 1, 100);
      final k = roundTrip(p).main.requireLayer('a').prop(Props.opacity).keyframes.first;
      expect(k.easing.type, EaseType.bezier);
      expect(k.easing.x1, closeTo(0.16, 1e-9));
    });

    test('apply_ease restyles keys in a time range, keeps holds', () {
      final p = project();
      solid(p, 'a');
      solid(p, 'b');
      key(p, 'a', 'position', 0, [0, 0, 0]);
      key(p, 'a', 'position', 1, [100, 0, 0]);
      key(p, 'a', 'position', 5, [200, 0, 0]);
      key(p, 'a', 'opacity', 0, 0, ease: 'hold');
      key(p, 'a', 'opacity', 1, 100);
      key(p, 'b', 'scale', 0.5, [50, 50, 100]);
      key(p, 'b', 'scale', 1.5, [100, 100, 100]);
      final r = run(p, {'op': 'apply_ease', 'layers': ['a', 'b'], 'preset': 'smooth_out', 'to': 2});
      expect(r.log.last, contains('5')); // 2 position + 1 opacity (the hold stays) + 2 scale
      final a = p.main.requireLayer('a');
      expect(a.prop(Props.position).keyframes[0].easing.type, EaseType.bezier);
      expect(a.prop(Props.position).keyframes[2].easing.type, EaseType.easyEase); // t = 5 is outside
      expect(a.prop(Props.opacity).keyframes[0].easing.type, EaseType.hold);
      expect(a.prop(Props.opacity).keyframes[1].easing.type, EaseType.bezier);
      expect(p.main.requireLayer('b').prop(Props.scale).keyframes[0].easing.x1, closeTo(0.22, 1e-9));
      run(p, {'op': 'apply_ease', 'target': 'a', 'prop': 'position', 'preset': 'linear'});
      expect(a.prop(Props.position).keyframes[2].easing.type, EaseType.linear);
      expect(a.prop(Props.opacity).keyframes[1].easing.type, EaseType.bezier);
      expect(() => run(p, {'op': 'apply_ease', 'layers': ['a'], 'preset': 'wobble'}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'apply_ease', 'layers': ['a'], 'preset': 'snap', 'from': 50}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'apply_ease', 'layers': ['a']}), throwsA(isA<CommandError>()));
    });

    test('stagger_keys offsets each layer for overlapping motion', () {
      final p = project();
      for (final id in ['a', 'b', 'c']) {
        solid(p, id);
        key(p, id, 'opacity', 1, 0);
        key(p, id, 'opacity', 2, 100);
        key(p, id, 'scale', 1, [80, 80, 100]);
      }
      run(p, {'op': 'stagger_keys', 'layers': ['a', 'b', 'c'], 'offset': 0.1});
      double first(String id, String prop) => p.main.requireLayer(id).prop(prop).keyframes.first.time;
      expect(first('a', 'opacity'), closeTo(1.0, 1e-9));
      expect(first('b', 'opacity'), closeTo(1.1, 1e-9));
      expect(first('c', 'opacity'), closeTo(1.2, 1e-9));
      expect(first('c', 'scale'), closeTo(1.2, 1e-9));
      expect(p.main.requireLayer('c').start, 0); // in-points stay
      run(p, {'op': 'stagger_keys', 'layers': ['a', 'b', 'c'], 'offset': 0.5, 'prop': 'scale', 'reverse': true});
      expect(first('a', 'scale'), closeTo(2.0, 1e-9));
      expect(first('c', 'scale'), closeTo(1.2, 1e-9));
      expect(first('a', 'opacity'), closeTo(1.0, 1e-9));
      expect(() => run(p, {'op': 'stagger_keys', 'layers': ['a', 'b']}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'stagger_keys', 'offset': 0.1}), throwsA(isA<CommandError>()));
    });
  });

  group('markers', () {
    test('add, list, update, remove; saved in the project JSON', () {
      final p = project();
      solid(p, 'a');
      run(p, {'op': 'add_marker', 'time': 4, 'label': 'twist', 'color': '#FF0000'});
      run(p, {'op': 'add_marker', 'time': 1.5, 'label': 'intro'});
      run(p, {'op': 'add_marker', 'time': 2, 'label': 'hit', 'layer': 'a'});
      expect(p.main.markers.map((m) => m.label).toList(), ['intro', 'hit', 'twist']);
      expect(p.main.markers.last.color, 0xFFFF0000);
      expect(p.main.markers[1].layerId, 'a');
      expect(p.main.toJson()['markers'], isA<List>());
      final q = roundTrip(p);
      expect(q.main.markers.length, 3);
      expect(q.main.markers[1].layerId, 'a');
      expect(q.main.markers.last.time, 4);
      expect(q.main.copy().markers.length, 3);

      final listed = jsonDecode(run(p, {'op': 'list_markers'}).log.last) as List;
      expect(listed.length, 3);
      expect(listed.last['color'], '#FF0000');
      expect((jsonDecode(run(p, {'op': 'list_markers', 'layer': 'a'}).log.last) as List).length, 1);

      run(p, {'op': 'add_marker', 'time': 4, 'label': 'the twist'}); // same time: updated, not doubled
      expect(p.main.markers.length, 3);
      expect(p.main.markers.last.label, 'the twist');
      expect(p.main.markers.last.color, 0xFFFF0000);

      run(p, {'op': 'remove_marker', 'label': 'intro'});
      expect(p.main.markers.length, 2);
      expect(() => run(p, {'op': 'remove_marker', 'time': 2}), throwsA(isA<CommandError>())); // a layer marker needs "layer"
      run(p, {'op': 'remove_marker', 'time': 2, 'layer': 'a'});
      expect(p.main.markers.single.label, 'the twist');
      expect(() => run(p, {'op': 'remove_marker'}), throwsA(isA<CommandError>()));
      run(p, {'op': 'remove_marker', 'all': true});
      expect(p.main.markers, isEmpty);
      expect(p.main.toJson().containsKey('markers'), isFalse);
      // An old project has no markers field.
      expect(Composition.fromJson({'id': 'c', 'width': 100, 'height': 100}).markers, isEmpty);
    });

    test('markers of a removed layer are dropped; undo restores markers', () {
      final p = project();
      solid(p, 'a');
      final before = ProjectSnapshot.take(p);
      run(p, {'op': 'add_marker', 'time': 2, 'layer': 'a'});
      run(p, {'op': 'add_marker', 'time': 3});
      run(p, {'op': 'remove_layer', 'layer': 'a'});
      expect((jsonDecode(run(p, {'op': 'list_markers'}).log.last) as List).length, 1);
      ProjectSnapshot.restore(p, before);
      expect(p.main.markers, isEmpty);
      expect(() => run(p, {'op': 'add_marker', 'time': 1, 'layer': 'ghost'}), throwsA(isA<CommandError>()));
    });

    test('snap_to_markers: start, end and keys within the tolerance', () {
      final p = project();
      solid(p, 'a', start: 1.1, duration: 2);
      solid(p, 'b', start: 5, duration: 2);
      key(p, 'a', 'opacity', 1.1, 0);
      key(p, 'a', 'opacity', 1.9, 100);
      expect(() => run(p, {'op': 'snap_to_markers', 'layers': ['a']}), throwsA(isA<CommandError>())); // no markers yet
      run(p, {'op': 'add_marker', 'time': 1});
      run(p, {'op': 'add_marker', 'time': 2});
      run(p, {'op': 'add_marker', 'time': 1.3, 'layer': 'a'});
      run(p, {'op': 'snap_to_markers', 'layers': ['a', 'b'], 'tolerance': 0.2});
      final a = p.main.requireLayer('a');
      expect(a.start, closeTo(1.0, 1e-9));
      expect(a.prop(Props.opacity).keyframes.first.time, closeTo(1.0, 1e-9)); // keys travel with the layer
      expect(p.main.requireLayer('b').start, 5); // too far from any marker
      expect(p.main.markers.firstWhere((m) => m.layerId == 'a').time, closeTo(1.2, 1e-9)); // its own marker travels too

      run(p, {'op': 'snap_to_markers', 'layers': ['a'], 'mode': 'keys', 'tolerance': 0.25});
      expect(a.prop(Props.opacity).keyframes.map((k) => k.time).toList(), [closeTo(1.0, 1e-9), closeTo(2.0, 1e-9)]);

      run(p, {'op': 'update_layer', 'layer': 'b', 'start': 0.1, 'duration': 2});
      run(p, {'op': 'snap_to_markers', 'layers': ['b'], 'mode': 'end', 'tolerance': 0.2});
      expect(p.main.requireLayer('b').end, closeTo(2.0, 1e-9));
      expect(() => run(p, {'op': 'snap_to_markers', 'layers': ['a'], 'mode': 'middle'}), throwsA(isA<CommandError>()));
    });
  });

  group('speed_ramp', () {
    Project withClip() {
      final p = project();
      run(p, {'op': 'add_layer', 'type': 'video', 'id': 'v1', 'media': 'v', 'start': 0, 'duration': 6});
      return p;
    }

    List<Layer> pieces(Project p) =>
        p.main.layers.where((l) => l.id == 'v1' || l.id.startsWith('v1_r')).toList()..sort((a, b) => a.start.compareTo(b.start));

    test('cuts into contiguous pieces with a continuous source time', () {
      final p = withClip();
      final r = run(p, {
        'op': 'speed_ramp', 'layer': 'v1', 'steps': 4,
        'points': [
          {'t': 2, 'speed': 1},
          {'t': 3, 'speed': 0.25},
          {'t': 4, 'speed': 0.25},
          {'t': 5, 'speed': 2},
        ],
      });
      final ps = pieces(p);
      expect(ps.length, 1 + 4 + 1 + 4 + 1); // before, ramp down, slow, ramp up, after
      expect(r.createdIds.length, ps.length - 1);
      expect(ps.first.id, 'v1');
      expect(ps.first.start, 0);
      expect(ps.first.speed, 1);
      expect(ps.last.end, closeTo(6, 1e-9)); // the timeline length stays
      expect(ps.last.speed, closeTo(2, 1e-9));
      for (int i = 0; i + 1 < ps.length; i++) {
        expect(ps[i + 1].start, closeTo(ps[i].end, 1e-9)); // no gaps
        expect(ps[i + 1].sourceIn, closeTo(ps[i].sourceTimeAt(ps[i].end), 1e-9)); // no jump in the footage
        expect(ps[i].speed, inInclusiveRange(0.25, 2.0));
      }
      // Speeds fall, then rise.
      final slow = ps.firstWhere((l) => (l.start - 3).abs() < 1e-9);
      expect(slow.speed, closeTo(0.25, 1e-9));
      expect(slow.duration, closeTo(1, 1e-9));
      // Source used: 2 s at 1x, less than 1 s through each ramp.
      expect(slow.sourceIn, inExclusiveRange(2.25, 3.0));
      expect(roundTrip(p).main.layers.length, p.main.layers.length);
    });

    test('running it again replaces the ramp; clear puts the layer back', () {
      final p = withClip();
      run(p, {'op': 'speed_ramp', 'layer': 'v1', 'points': [{'t': 1, 'speed': 1}, {'t': 2, 'speed': 0.5}]});
      final n1 = p.main.layers.length;
      expect(n1, greaterThan(2));
      run(p, {'op': 'speed_ramp', 'layer': 'v1', 'points': [[1, 1], [2, 0.5]]});
      expect(p.main.layers.length, n1);
      expect(pieces(p).last.end, closeTo(6, 1e-9));
      run(p, {'op': 'speed_ramp', 'layer': 'v1', 'points': [{'t': 3, 'speed': 4}], 'mute': true});
      expect(p.main.layers.length, 1); // one speed for the whole layer
      expect(p.main.requireLayer('v1').speed, 4);
      expect(p.main.requireLayer('v1').duration, closeTo(6, 1e-9));
      expect(p.main.requireLayer('v1').prop(Props.volume).staticValue, [0.0]);
      run(p, {'op': 'speed_ramp', 'layer': 'v1', 'points': [{'t': 1, 'speed': 1}, {'t': 2, 'speed': 0.5}]});
      run(p, {'op': 'speed_ramp', 'layer': 'v1', 'clear': true});
      expect(p.main.layers.length, 1);
      expect(p.main.requireLayer('v1').speed, 1);
      expect(p.main.requireLayer('v1').duration, closeTo(6, 1e-9));
      expect(p.main.requireLayer('v1').sourceIn, 0);
    });

    test('warns when the source is too short; rejects bad input', () {
      final p = withClip();
      final r = run(p, {'op': 'speed_ramp', 'layer': 'v1', 'points': [{'t': 0, 'speed': 8}]});
      expect(r.log.join('\n'), contains('of source'));
      solid(p, 's');
      expect(() => run(p, {'op': 'speed_ramp', 'layer': 's', 'points': [{'t': 0, 'speed': 2}]}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'speed_ramp', 'layer': 'v1', 'points': [{'t': 0, 'speed': 0}]}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'speed_ramp', 'layer': 'v1', 'points': [{'speed': 2}]}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'speed_ramp', 'layer': 'v1', 'points': 'fast'}), throwsA(isA<CommandError>()));
    });
  });

  group('wiring', () {
    test('every op is registered and documented', () {
      for (final op in AnimCommands.ops) {
        expect(EditCommands.ops, contains(op), reason: op);
        expect(commandSpec, contains(op), reason: op);
      }
      final presets = jsonDecode(run(project(), {'op': 'list_ease_presets'}).log.last) as Map;
      expect(presets.keys, containsAll(EasePresets.names));
    });

    test('a failed batch leaves no modifier or marker behind', () {
      final p = project();
      solid(p, 'a');
      expect(
          () => run(p, {
                'op': 'batch',
                'commands': [
                  {'op': 'add_marker', 'time': 1},
                  {'op': 'set_modifier', 'target': 'a', 'prop': 'opacity', 'type': 'wiggle'},
                  {'op': 'set_modifier', 'target': 'a', 'prop': 'opacity', 'type': 'nope'},
                ],
              }),
          throwsA(isA<CommandError>()));
      expect(p.main.markers, isEmpty);
      expect(p.main.requireLayer('a').prop(Props.opacity).modifiers, isNull);
    });
  });
}
