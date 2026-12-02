// v4-text: range text animators (text_animator), the animators outline_fill /
// neon_on / glass_word / type_cursor / blur_in_words, ring_text and the
// Indian counter formats.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/ai/command_spec.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/commands/text_commands.dart';
import 'package:motionai/core/engine/text_clusters.dart';
import 'package:motionai/core/engine/text_v4.dart';
import 'package:motionai/core/model/layer.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/core/model/text_range.dart';
import 'package:motionai/core/presets/components.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';
import 'package:motionai/ui/preview/fx/layer_cache.dart';
import 'package:motionai/ui/preview/fx/text_fx_v4.dart';

Project project({double w = 1920, double h = 1080}) => Project(
      id: 'p',
      name: 'Text',
      main: Composition(id: 'main', name: 'Main', width: w, height: h, fps: 30, duration: 10, background: 0xFF000000),
    );

CommandResult run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

Layer lay(Project p, String id) => p.main.requireLayer(id);

Future<Uint8List> render(WidgetTester tester, Project p, double t, {bool draft = false}) async {
  final comp = p.main;
  tester.view.physicalSize = Size(comp.width, comp.height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: RepaintBoundary(key: key, child: CompositionCanvas(project: p, time: t, draft: draft))),
  ));
  expect(tester.takeException(), isNull);
  late Uint8List bytes;
  await tester.runAsync(() async {
    final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await ro.toImage();
    bytes = (await img.toByteData())!.buffer.asUint8List();
    img.dispose();
  });
  return bytes;
}

int lit(Uint8List px) {
  var n = 0;
  for (int i = 0; i + 3 < px.length; i += 4) {
    if (px[i] > 90 || px[i + 1] > 90 || px[i + 2] > 90) n++;
  }
  return n;
}

void main() {
  group('text_animator (range animators)', () {
    test('adds, stores, replaces by id and removes', () {
      final p = project();
      run(p, {'op': 'add_layer', 'type': 'text', 'id': 't', 'text': 'ONE TWO THREE', 'start': 1, 'duration': 4});
      final r = run(p, {
        'op': 'text_animator', 'layer': 't', 'by': 'word',
        'props': {'opacity': 0, 'offset': [0, 40], 'scale': 80, 'rotation': -6, 'blur': 12, 'tracking': 8, 'color': '#FF0000'},
        'start': 0.2, 'duration': 0.6, 'stagger': 0.1, 'order': 'center', 'ease': 'ease_out', 'mode': 'in',
      });
      expect(r.log.join(' '), contains('ta1'));
      final a = lay(p, 't').text!.rangeAnimators.single;
      expect(a.id, 'ta1');
      expect(a.by, 'word');
      expect(a.opacity, 0);
      expect(a.dy, 40);
      expect(a.scale, 80);
      expect(a.rotation, -6);
      expect(a.blur, 12);
      expect(a.tracking, 8);
      expect(a.color, 0xFFFF0000);
      expect(a.order, 'center');
      expect(a.start, 0.2);
      expect(a.seed, isNot(0));

      // same id replaces, a new one is added
      run(p, {'op': 'text_animator', 'layer': 't', 'id': 'ta1', 'by': 'chars', 'props': {'opacity': 0}});
      expect(lay(p, 't').text!.rangeAnimators.single.by, 'char');
      run(p, {'op': 'text_animator', 'layer': 't', 'props': {'scale': 110}, 'mode': 'loop'});
      expect(lay(p, 't').text!.rangeAnimators.map((x) => x.id), ['ta1', 'ta2']);
      expect(lay(p, 't').text!.rangeAnimators.last.duration, 1.2);

      run(p, {'op': 'remove_text_animator', 'layer': 't', 'id': 'ta1'});
      expect(lay(p, 't').text!.rangeAnimators.single.id, 'ta2');
      expect(() => run(p, {'op': 'remove_text_animator', 'layer': 't', 'id': 'nope'}), throwsA(isA<CommandError>()));
      run(p, {'op': 'remove_text_animator', 'layer': 't'});
      expect(lay(p, 't').text!.rangeAnimators, isEmpty);
    });

    test('JSON round trip, copy and old projects', () {
      final p = project();
      run(p, {'op': 'add_layer', 'type': 'text', 'id': 't', 'text': 'A B', 'start': 0, 'duration': 4});
      run(p, {'op': 'text_animator', 'layer': 't', 'by': 'line', 'props': {'offset': [-30, 0], 'opacity': 20}, 'order': 'random', 'seed': 7});
      final l = lay(p, 't');
      final back = Layer.fromJson(jsonDecode(jsonEncode(l.toJson())) as Map<String, dynamic>);
      expect(back.text!.rangeAnimators.single.signature, l.text!.rangeAnimators.single.signature);
      expect(l.text!.copy().rangeAnimators.single.signature, l.text!.rangeAnimators.single.signature);
      expect(identical(l.text!.copy().rangeAnimators.single, l.text!.rangeAnimators.single), isFalse);
      expect(TextData.fromJson({'text': 'x'}).rangeAnimators, isEmpty);
      expect(TextData().toJson().containsKey('rangeAnimators'), isFalse);
    });

    test('bad input is rejected and changes nothing', () {
      final p = project();
      run(p, {'op': 'add_layer', 'type': 'text', 'id': 't', 'text': 'HELLO', 'start': 0, 'duration': 4});
      run(p, {'op': 'add_layer', 'type': 'solid', 'id': 's', 'start': 0, 'duration': 4});
      final bad = <Map<String, dynamic>>[
        {'op': 'text_animator', 'layer': 't'},
        {'op': 'text_animator', 'layer': 't', 'props': {}},
        {'op': 'text_animator', 'layer': 't', 'props': {'wobble': 3}},
        {'op': 'text_animator', 'layer': 't', 'props': {'offset': 12}},
        {'op': 'text_animator', 'layer': 't', 'props': {'opacity': 'low'}},
        {'op': 'text_animator', 'layer': 't', 'by': 'sentence', 'props': {'opacity': 0}},
        {'op': 'text_animator', 'layer': 't', 'order': 'sideways', 'props': {'opacity': 0}},
        {'op': 'text_animator', 'layer': 't', 'mode': 'bounce', 'props': {'opacity': 0}},
        {'op': 'text_animator', 'layer': 't', 'ease': 'wiggly', 'props': {'opacity': 0}},
        {'op': 'text_animator', 'layer': 's', 'props': {'opacity': 0}},
        {'op': 'text_animator', 'layer': 'missing', 'props': {'opacity': 0}},
      ];
      for (final c in bad) {
        expect(() => run(p, c), throwsA(isA<CommandError>()), reason: '$c');
      }
      expect(lay(p, 't').text!.rangeAnimators, isEmpty);
      for (int i = 0; i < TextCommands.maxAnimators; i++) {
        run(p, {'op': 'text_animator', 'layer': 't', 'props': {'opacity': 0}});
      }
      expect(() => run(p, {'op': 'text_animator', 'layer': 't', 'props': {'opacity': 0}}), throwsA(isA<CommandError>()));
      run(p, {'op': 'text_animator', 'layer': 't', 'props': {'opacity': 0}, 'replace': true});
      expect(lay(p, 't').text!.rangeAnimators.length, 1);
    });

    test('text_animators key on add_layer / update_layer replaces the list', () {
      final p = project();
      run(p, {
        'op': 'add_layer', 'type': 'text', 'id': 't', 'text': 'ONE TWO', 'start': 0, 'duration': 4,
        'text_animators': [
          {'by': 'word', 'props': {'opacity': 0, 'blur': 10}},
          {'id': 'exit', 'by': 'char', 'mode': 'out', 'props': {'opacity': 0}},
        ],
      });
      expect(lay(p, 't').text!.rangeAnimators.map((a) => a.id), ['ta1', 'exit']);
      run(p, {'op': 'update_layer', 'layer': 't', 'font_size': 80});
      expect(lay(p, 't').text!.rangeAnimators.length, 2, reason: 'other text keys leave the animators alone');
      run(p, {'op': 'update_layer', 'layer': 't', 'text_animators': 'none'});
      expect(lay(p, 't').text!.rangeAnimators, isEmpty);
      expect(() => run(p, {'op': 'update_layer', 'layer': 't', 'text_animators': 'fast'}), throwsA(isA<CommandError>()));
      expect(
          () => run(p, {
                'op': 'update_layer', 'layer': 't',
                'text_animators': [
                  {'id': 'a', 'props': {'opacity': 0}},
                  {'id': 'a', 'props': {'opacity': 0}},
                ],
              }),
          throwsA(isA<CommandError>()));
    });

    test('mode out ends with the layer by default', () {
      final p = project();
      run(p, {'op': 'add_layer', 'type': 'text', 'id': 't', 'text': 'ABCDE', 'start': 2, 'duration': 4});
      run(p, {'op': 'text_animator', 'layer': 't', 'mode': 'out', 'props': {'opacity': 0}, 'duration': 0.5, 'stagger': 0.1});
      final a = lay(p, 't').text!.rangeAnimators.single;
      expect(a.ease, 'ease_in');
      expect(a.start, closeTo(4 - (4 * 0.1 + 0.5), 1e-9));
      expect(a.amountAt(0, a.start), 0);
      expect(a.amountAt(4, 4.0), closeTo(1, 1e-9));
    });

    test('orders: forward, reverse, center, random (stable permutation)', () {
      final a = TextRangeAnimator();
      expect(a.ranks(4), [0, 1, 2, 3]);
      a.order = 'reverse';
      expect(a.ranks(4), [3, 2, 1, 0]);
      a.order = 'center';
      expect(a.ranks(5), [2, 1, 0, 1, 2]);
      expect(a.ranks(4), [1, 0, 0, 1]);
      expect(a.maxRank(5), 2);
      expect(a.maxRank(4), 1);
      a.order = 'random';
      a.seed = 1234;
      final r = a.ranks(9);
      expect(r.toSet(), {0, 1, 2, 3, 4, 5, 6, 7, 8});
      expect(a.ranks(9), r, reason: 'same seed, same order');
      expect(a.ranks(0), isEmpty);
      expect(a.ranks(1), [0]);
    });

    test('amount: in releases, out reaches, loop swings; staggered and eased', () {
      final a = TextRangeAnimator(duration: 0.4, stagger: 0.1, start: 0.5, ease: 'ease_out');
      expect(a.amountAt(0, 0), 1);
      expect(a.amountAt(0, 0.5), 1);
      expect(a.amountAt(0, 0.9), closeTo(0, 1e-9));
      expect(a.amountAt(3, 0.9), greaterThan(0), reason: 'later units are still on their way');
      expect(a.amountAt(3, 1.2), closeTo(0, 1e-9));
      // monotonic, no jumps
      var prev = 1.0;
      for (double t = 0.5; t <= 0.9001; t += 0.02) {
        final v = a.amountAt(0, t);
        expect(v, lessThanOrEqualTo(prev + 1e-9));
        expect(prev - v, lessThan(0.25));
        prev = v;
      }
      expect(a.endTime(4), closeTo(0.5 + 0.3 + 0.4, 1e-9));
      expect(a.activeAt(4, 1.1), isTrue);
      expect(a.activeAt(4, 1.25), isFalse);

      final o = TextRangeAnimator(mode: 'out', duration: 0.4, start: 2);
      expect(o.amountAt(0, 1.9), 0);
      expect(o.amountAt(0, 2.4), closeTo(1, 1e-9));
      expect(o.activeAt(3, 1.9), isFalse);
      expect(o.activeAt(3, 2.1), isTrue);

      final lp = TextRangeAnimator(mode: 'loop', duration: 1.0, start: 0);
      expect(lp.amountAt(0, 0), 0);
      expect(lp.amountAt(0, 0.5), closeTo(1, 1e-9));
      expect(lp.amountAt(0, 1.0), closeTo(0, 1e-9));
      expect(lp.amountAt(0, 1.5), closeTo(1, 1e-9));
    });

    test('state: props scale with the amount and rest at 0', () {
      final a = TextRangeAnimator(opacity: 0, dx: 10, dy: -40, scale: 50, rotation: 90, blur: 20, tracking: 6, color: 0xFFFF0000);
      expect(a.state(0).isRest, isTrue);
      final full = a.state(1, 2);
      expect(full.opacity, 0);
      expect(full.dx, closeTo(10 + 6 * 2, 1e-9));
      expect(full.dy, -40);
      expect(full.scale, 0.5);
      expect(full.rotation, 90);
      expect(full.blur, 20);
      expect(full.colorMix, 1);
      expect(full.color, 0xFFFF0000);
      final half = a.state(0.5, -1);
      expect(half.opacity, closeTo(0.5, 1e-9));
      expect(half.dx, closeTo((10 - 6) * 0.5, 1e-9));
      expect(half.scale, closeTo(0.75, 1e-9));
      // an overshooting ease never gives a negative opacity or blur
      final over = a.state(-0.2);
      expect(over.opacity, 1);
      expect(over.blur, 0);
      expect(TextRangeAnimator(scale: 120).state(1).colorMix, 0);
    });

    test('units are whole letter clusters (Devanagari), words and lines', () {
      const hindi = 'राजस्थान की कहानी';
      expect(TextV4.unitCount(hindi, 'char'), TextClusters.split(hindi).where((s) => s.trim().isNotEmpty).length);
      expect(TextV4.unitCount('स्था', 'char'), 1, reason: 'a conjunct with its matra is one unit');
      expect(TextV4.unitCount('क्षत्रिय', 'char'), lessThan('क्षत्रिय'.length));
      expect(TextV4.unitCount(hindi, 'word'), 3);
      expect(TextV4.unitCount('ONE\nTWO\n\nTHREE', 'line'), 3);
      expect(TextV4.unitCount('A B', 'char'), 2, reason: 'spaces are not units');
    });
  });

  group('named animators', () {
    test('listed, labelled, accepted and documented', () {
      for (final a in TextV4.animators) {
        expect(TextAnimators.all, contains(a));
        expect(TextAnimators.label(a), isNot(a));
        expect(commandSpec, contains(a), reason: a);
        final p = project();
        run(p, {'op': 'add_layer', 'type': 'text', 'id': 't', 'text': 'HELLO WORLD', 'animator': a});
        expect(lay(p, 't').text!.animator, a);
        expect(V4TextFx.handles(lay(p, 't').text!), isTrue);
      }
      expect(TextV4.looks.every(TextV4.animators.contains), isTrue);
      expect(TextAnimators.all.toSet().length, TextAnimators.all.length);
    });

    test('outline_fill: outlines first, the fill overlaps and ends full', () {
      expect(TextV4.outlineLevel(0, 6, 0, 1), 0);
      expect(TextV4.outlineLevel(0, 6, 0.3, 1), closeTo(1, 1e-9));
      expect(TextV4.outlineLevel(5, 6, 0.1, 1), 0);
      expect(TextV4.outlineLevel(5, 6, 0.6, 1), closeTo(1, 1e-9));
      expect(TextV4.fillWipe(0.3, 1), 0);
      expect(TextV4.fillWipe(0.4, 1), greaterThan(0), reason: 'the wipe starts before the last outline is done');
      expect(TextV4.outlineLevel(5, 6, 0.4, 1), lessThan(1));
      expect(TextV4.fillWipe(1, 1), closeTo(1, 1e-9));
      var prev = 0.0;
      for (double t = 0; t <= 1.0001; t += 0.05) {
        final w = TextV4.fillWipe(t, 1);
        expect(w, greaterThanOrEqualTo(prev - 1e-9));
        prev = w;
      }
    });

    test('neon_on: flickers, then stays on; words strike a little apart', () {
      expect(TextV4.neonLevel(-0.1, 1), 0);
      expect(TextV4.neonLevel(0.0, 1), 0);
      final seen = {for (double t = 0; t < 1; t += 0.01) TextV4.neonLevel(t, 1)};
      expect(seen.length, greaterThan(4), reason: 'several brightness steps');
      expect(TextV4.neonLevel(0.27, 1), 1);
      expect(TextV4.neonLevel(0.33, 1), lessThan(0.5), reason: 'drops again after the first strike');
      expect(TextV4.neonLevel(1.0, 1), 1);
      expect(TextV4.neonLevel(5.0, 1), 1);
      expect(TextV4.neonLag(0, 99), 0);
      for (int w = 1; w < 12; w++) {
        expect(TextV4.neonLag(w, 99), inInclusiveRange(0, 1));
        expect(TextV4.neonLag(w, 99), TextV4.neonLag(w, 99));
      }
      expect(TextV4.neonLevel(TextV4.settleTime('neon_on', 1), 1, 1), 1, reason: 'the slowest word is on at settle');
    });

    test('glass_word: enters eased, one highlight pass', () {
      expect(TextV4.glassIn(0, 1), 0);
      expect(TextV4.glassIn(0.4, 1), closeTo(1, 1e-9));
      expect(TextV4.glassSweep(0.1, 1), -1);
      expect(TextV4.glassSweep(0.5, 1), inInclusiveRange(0, 1));
      expect(TextV4.glassSweep(1.0, 1), -1);
      expect(TextV4.glassSweep(0.3, 1), lessThan(TextV4.glassSweep(0.8, 1)));
    });

    test('type_cursor: typewriter pace, solid while typing, blinking after', () {
      expect(TextV4.typedCount(10, 0, 2), 0);
      expect(TextV4.typedCount(10, 1, 2), 5);
      expect(TextV4.typedCount(10, 9, 2), 10);
      expect(TextV4.typedCount(0, 1, 2), 0);
      expect(TextV4.cursorOn(-0.1, 2), isFalse);
      expect(TextV4.cursorOn(1, 2), isTrue);
      expect(TextV4.cursorOn(2.1, 2), isTrue);
      expect(TextV4.cursorOn(2 + TextV4.cursorPeriod * 0.8, 2), isFalse);
      expect(TextV4.cursorOn(2 + TextV4.cursorPeriod * 1.2, 2), isTrue);
    });

    test('blur_in_words is a word range animator that ends at anim_duration', () {
      final a = TextV4.blurInWords(5, 1.5, 100);
      expect(a.by, 'word');
      expect(a.mode, 'in');
      expect(a.opacity, 0);
      expect(a.blur, greaterThan(0));
      expect(a.endTime(5), closeTo(1.5, 1e-9));
      expect(a.stagger, lessThan(a.duration), reason: 'words overlap');
      expect(TextV4.blurInWords(1, 1.5, 100).endTime(1), lessThanOrEqualTo(1.5));
    });

    test('layer cache: the fingerprint moves while an animator runs and holds once settled', () {
      final p = project();
      run(p, {'op': 'add_layer', 'type': 'text', 'id': 't', 'text': 'ONE TWO', 'start': 0, 'duration': 6, 'anim_duration': 1});
      int? sig(double t) => LayerSig.content(p, lay(p, 't'), t, draft: true, playing: false);
      expect(sig(3.0), sig(3.5));
      run(p, {'op': 'text_animator', 'layer': 't', 'by': 'word', 'props': {'opacity': 0}, 'duration': 0.5});
      expect(sig(0.1), isNot(sig(0.2)));
      expect(sig(3.0), sig(3.5));
      run(p, {'op': 'text_animator', 'layer': 't', 'id': 'breath', 'mode': 'loop', 'props': {'scale': 106}});
      expect(sig(3.0), isNot(sig(3.5)), reason: 'a loop never settles');
      run(p, {'op': 'update_layer', 'layer': 't', 'text_animators': 'none', 'animator': 'neon_on'});
      expect(sig(0.1), isNot(sig(0.2)));
      expect(sig(3.0), sig(3.5));
    });
  });

  group('ring_text', () {
    test('one layer per letter cluster on the circle, turned to the tangent', () {
      final p = project();
      final r = run(p, {'op': 'add_component', 'type': 'ring_text', 'id': 'rt', 'text': 'ABCD', 'radius': 300, 'x': 960, 'y': 540, 'size': 60, 'start': 0, 'duration': 5});
      expect(r.createdIds, containsAll(['rt_g', 'rt_ring', 'rt_ch0', 'rt_ch3']));
      expect(lay(p, 'rt_ch0').parentId, 'rt_ring');
      expect(lay(p, 'rt_ring').parentId, 'rt_g');
      for (int i = 0; i < 4; i++) {
        final l = lay(p, 'rt_ch$i');
        final pos = l.prop(Props.position).valueAt(1);
        expect(pos[0] * pos[0] + pos[1] * pos[1], closeTo(300.0 * 300.0, 1), reason: 'letter $i sits on the radius');
        expect(pos[1], lessThan(0), reason: 'a short text is centred on the top');
      }
      final first = lay(p, 'rt_ch0'), last = lay(p, 'rt_ch3');
      expect(first.prop(Props.position).valueAt(1)[0], lessThan(0));
      expect(last.prop(Props.position).valueAt(1)[0], greaterThan(0));
      expect(first.prop(Props.rotation).valueAt(1)[2], lessThan(0));
      expect(last.prop(Props.rotation).valueAt(1)[2], greaterThan(0));
      expect(first.prop(Props.rotation).valueAt(1)[2], closeTo(-last.prop(Props.rotation).valueAt(1)[2], 1e-6));
      expect(first.prop(Props.opacity).valueAt(0)[0], 0);
      expect(first.prop(Props.opacity).valueAt(2)[0], 100);
    });

    test('spin, draw, arc, flip, border and Devanagari clusters', () {
      final p = project();
      run(p, {
        'op': 'ring_text', 'id': 'rt', 'text': 'श्री राजस्थान', 'radius': 0.25, 'size': 0.05, 'spin': 12, 'draw': 1.0, 'arc': 360,
        'border': true, 'start': 1, 'duration': 6,
      });
      final letters = TextClusters.split('श्री राजस्थान').where((s) => s.trim().isNotEmpty).toList();
      for (int i = 0; i < letters.length; i++) {
        expect(lay(p, 'rt_ch$i').text!.text, letters[i]);
      }
      expect(p.main.layerById('rt_ch${letters.length}'), isNull);
      final ring = lay(p, 'rt_ring').prop(Props.rotation);
      expect(ring.valueAt(1)[2], 0);
      expect(ring.valueAt(7)[2], closeTo(12 * 6, 1e-6));
      expect(ring.valueAt(4)[2], closeTo(12 * 3, 1e-6), reason: 'steady spin');
      expect(lay(p, 'rt_ch0').start, 1);
      expect(lay(p, 'rt_ch${letters.length - 1}').start, closeTo(2.0, 1e-9), reason: 'draw: letters come one after another');
      expect(p.main.layerById('rt_rim_out'), isNotNull);
      expect(p.main.layerById('rt_rim_in'), isNotNull);

      final q = project();
      run(q, {'op': 'ring_text', 'id': 'b', 'text': 'ABC', 'radius': 300, 'size': 60, 'flip': true, 'start': 0, 'duration': 5});
      for (int i = 0; i < 3; i++) {
        expect(lay(q, 'b_ch$i').prop(Props.position).valueAt(1)[1], greaterThan(0), reason: 'flip sets the text on the bottom');
      }
      expect(lay(q, 'b_ch0').prop(Props.position).valueAt(1)[0], lessThan(lay(q, 'b_ch2').prop(Props.position).valueAt(1)[0]),
          reason: 'still reads left to right');
      expect(() => run(q, {'op': 'ring_text', 'text': '   '}), throwsA(isA<CommandError>()));
    });

    test('registered as a component and an op, with defaults', () {
      expect(Components.types, contains('ring_text'));
      expect(Components.label('ring_text'), isNot('ring_text'));
      expect(EditCommands.ops, containsAll(['text_animator', 'remove_text_animator', 'ring_text']));
      final p = project();
      final r = run(p, {'op': 'add_component', 'type': 'ring_text'});
      expect(r.createdIds.length, greaterThan(10));
    });
  });

  group('Indian counter formats', () {
    test('grouping, lakh, crore, indian_short', () {
      expect(CounterFormat.group('1234567'), '12,34,567');
      expect(CounterFormat.group('123'), '123');
      expect(CounterFormat.group('1000'), '1,000');
      expect(CounterFormat.group('100000'), '1,00,000');
      expect(CounterFormat.group('123456789'), '12,34,56,789');
      expect(CounterFormat.format(1234567, 'indian', 0), '12,34,567');
      expect(CounterFormat.format(1234567.5, 'indian', 2), '12,34,567.50');
      expect(CounterFormat.format(-250000, 'indian', 0), '-2,50,000');
      expect(CounterFormat.format(1000000, 'lakh', 0), '10 LAKH');
      expect(CounterFormat.format(12000000, 'crore', 1), '1.2 CRORE');
      expect(CounterFormat.format(45000, 'indian_short', 1), '45,000');
      expect(CounterFormat.format(4500000, 'indian_short', 0), '45 LAKH');
      expect(CounterFormat.format(12000000, 'indian_short', 1), '1.2 CRORE');
    });

    test('counter text key and component; defaults unchanged', () {
      final p = project();
      run(p, {
        'op': 'add_layer', 'type': 'text', 'id': 't', 'start': 0, 'duration': 5,
        'counter': {'from': 0, 'to': 1000000, 'format': 'lakh', 'suffix': '+', 'duration': 1, 'delay': 0},
      });
      final c = lay(p, 't').text!.counter!;
      expect(c.format, 'lakh');
      expect(c.valueAt(5), '10 LAKH+');
      expect(c.valueAt(0), '0 LAKH+');
      final back = Layer.fromJson(jsonDecode(jsonEncode(lay(p, 't').toJson())) as Map<String, dynamic>);
      expect(back.text!.counter!.valueAt(5), '10 LAKH+');

      run(p, {'op': 'add_component', 'type': 'counter', 'id': 'cr', 'to': 12000000, 'format': 'crore', 'decimals': 1, 'start': 0, 'duration': 5});
      expect(lay(p, 'cr_num').text!.counter!.valueAt(4.9), '1.2 CRORE');
      run(p, {'op': 'add_component', 'type': 'counter', 'id': 'ind', 'to': 1234567, 'format': 'indian', 'start': 0, 'duration': 5});
      expect(lay(p, 'ind_num').text!.counter!.valueAt(4.9), '12,34,567');

      // no format: exactly the old output and the old JSON
      run(p, {'op': 'add_component', 'type': 'counter', 'id': 'old', 'to': 1234567, 'start': 0, 'duration': 5});
      final old = lay(p, 'old_num').text!.counter!;
      expect(old.format, '');
      expect(old.valueAt(4.9), '1,234,567');
      expect(old.toJson().containsKey('format'), isFalse);
      expect(CounterSpec(to: 3000000).valueAt(99), '3,000,000');
      expect(CounterSpec.fromJson({'to': 5}).format, '');

      expect(() => run(p, {'op': 'update_layer', 'layer': 't', 'counter': {'to': 5, 'format': 'million'}}), throwsA(isA<CommandError>()));
      run(p, {'op': 'update_layer', 'layer': 't', 'counter': {'to': 1234567, 'format': 'none', 'delay': 0, 'duration': 1}});
      expect(lay(p, 't').text!.counter!.valueAt(5), '1,234,567');
    });
  });

  group('docs', () {
    test('the AI spec documents every v4-text op, key and component', () {
      for (final k in [
        'text_animator {', 'remove_text_animator {', 'ring_text {', 'text_animators', 'by: char|word|line', 'forward|reverse|center|random',
        'in|out|loop', 'tracking', 'outline_fill', 'neon_on', 'glass_word', 'type_cursor', 'blur_in_words', 'start_angle', 'spin',
        'lakh', 'crore', 'indian_short', '12,34,567',
      ]) {
        expect(commandSpec, contains(k), reason: k);
      }
      final block = commandSpec.substring(commandSpec.indexOf('v4-text >>>'), commandSpec.indexOf('<<< v4-text'));
      expect(RegExp('WHEN').allMatches(block).length, greaterThanOrEqualTo(7));
      final manual = File('docs/v4/text_manual.md').readAsStringSync();
      for (final k in ['text_animator', 'remove_text_animator', 'ring_text', 'outline_fill', 'neon_on', 'glass_word', 'type_cursor', 'blur_in_words', 'indian_short']) {
        expect(manual, contains(k), reason: k);
      }
    });
  });

  group('render', () {
    testWidgets('every v4 animator paints through its whole life without exceptions', (tester) async {
      for (final a in TextV4.animators) {
        for (final text in ['HELLO WORLD', 'राजस्थान की कहानी']) {
          final p = project(w: 640, h: 360);
          run(p, {
            'op': 'add_layer', 'type': 'text', 'id': 't', 'text': text, 'font_size': 60, 'text_color': '#FFFFFF', 'shadow': true,
            'animator': a, 'anim_duration': 1.0, 'width': 620, 'height': 200, 'start': 0, 'duration': 5,
          });
          for (final t in [0.0, 0.2, 0.45, 0.7, 0.95, 1.1, 1.6, 3.0]) {
            await render(tester, p, t);
          }
          await render(tester, p, 0.5, draft: true);
          expect(lit(await render(tester, p, 3.0)), greaterThan(50), reason: '$a rests as visible text');
        }
      }
    });

    testWidgets('look animators also paint as outline-only text, with an edge and a box', (tester) async {
      for (final a in TextV4.looks) {
        final p = project(w: 640, h: 360);
        run(p, {
          'op': 'add_layer', 'type': 'text', 'id': 't', 'text': 'TWO LINES\nOF TEXT', 'font_size': 54, 'text_color': '#FFD54F',
          'animator': a, 'anim_duration': 0.8, 'outline': 3, 'stroke': 4, 'stroke_color': '#101010', 'box_color': '#202020',
          'lead_color': '#E53935', 'width': 620, 'height': 260, 'start': 0, 'duration': 4,
        });
        for (final t in [0.1, 0.4, 0.7, 2.0]) {
          await render(tester, p, t);
        }
      }
    });

    testWidgets('range animators: hidden before, visible after, every grain, order and mode paints', (tester) async {
      final p = project(w: 640, h: 360);
      run(p, {
        'op': 'add_layer', 'type': 'text', 'id': 't', 'text': 'ONE TWO THREE', 'font_size': 64, 'text_color': '#FFFFFF', 'shadow': false,
        'width': 620, 'height': 200, 'start': 0, 'duration': 5,
      });
      final plain = lit(await render(tester, p, 2.0));
      expect(plain, greaterThan(50));
      run(p, {'op': 'text_animator', 'layer': 't', 'by': 'char', 'props': {'opacity': 0}, 'start': 0.5, 'duration': 0.4, 'stagger': 0.05});
      expect(lit(await render(tester, p, 0.2)), 0, reason: 'opacity 0 until the animator starts');
      final mid = lit(await render(tester, p, 0.8));
      expect(mid, greaterThan(0));
      expect(mid, lessThan(plain));
      expect(lit(await render(tester, p, 3.0)), plain, reason: 'settled = the plain text');

      for (final by in TextRangeAnimator.bys) {
        for (final order in TextRangeAnimator.orders) {
          for (final mode in TextRangeAnimator.modes) {
            run(p, {
              'op': 'text_animator', 'layer': 't', 'replace': true, 'by': by, 'order': order, 'mode': mode, 'start': 0.2,
              'props': {'opacity': 10, 'offset': [12, -30], 'scale': 60, 'rotation': 25, 'blur': 8, 'tracking': 10, 'color': '#E53935'},
              'duration': 0.5, 'stagger': 0.08, 'ease': 'back',
            });
            for (final t in [0.0, 0.35, 0.6, 1.4]) {
              await render(tester, p, t);
            }
          }
        }
      }
      // two animators at once (in + out), Devanagari, an edge and a counter
      run(p, {'op': 'update_layer', 'layer': 't', 'text': 'श्री राजस्थान\nकी कहानी', 'stroke': 4, 'stroke_color': '#000000', 'text_animators': [
        {'by': 'word', 'props': {'opacity': 0, 'offset': [0, 30], 'blur': 10}},
        {'by': 'char', 'mode': 'out', 'order': 'random', 'props': {'opacity': 0, 'scale': 140}},
        {'by': 'line', 'mode': 'loop', 'props': {'tracking': 6}},
      ]});
      for (final t in [0.0, 0.3, 2.0, 4.6, 4.95]) {
        await render(tester, p, t);
        await render(tester, p, t, draft: true);
      }
      run(p, {'op': 'update_layer', 'layer': 't', 'counter': {'from': 0, 'to': 12000000, 'format': 'indian_short', 'decimals': 1, 'duration': 2}});
      for (final t in [0.1, 1.0, 3.0]) {
        await render(tester, p, t);
      }
    });

    testWidgets('ring_text paints (draw, spin, border)', (tester) async {
      final p = project(w: 640, h: 360);
      run(p, {
        'op': 'ring_text', 'id': 'rt', 'text': 'MOTION • GRAPHICS • ', 'radius': 120, 'x': 320, 'y': 180, 'size': 22, 'arc': 360, 'spin': 20,
        'draw': true, 'border': true, 'start': 0, 'duration': 4,
      });
      for (final t in [0.0, 0.5, 2.0, 3.9]) {
        await render(tester, p, t);
      }
      expect(lit(await render(tester, p, 2.0)), greaterThan(50));
    });
  });
}
