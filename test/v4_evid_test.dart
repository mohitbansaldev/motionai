// v4-evid: evidence & character kit 2 (docs/NR_CLIP_ANALYSIS.md gaps 4, 5, 9):
// loupe, analyzing_bar, flag_head, hand_prop, held_photo, light_door,
// newspaper_page, clipboard_doc, web_card, cross_out_grid, question_marks.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/ai/command_spec.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/engine/evaluator.dart';
import 'package:motionai/core/model/layer.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/core/presets/components.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3;

const double kW = 1920, kH = 1080;

const v4EvidTypes = [
  'loupe', 'analyzing_bar', 'flag_head', 'hand_prop', 'held_photo', 'light_door', 'newspaper_page', 'clipboard_doc',
  'web_card', 'cross_out_grid', 'question_marks',
];

Project project({double w = kW, double h = kH, double duration = 12}) {
  final p = Project(id: 'p', name: 'Evid', main: Composition(id: 'main', name: 'Main', width: w, height: h, fps: 30, duration: duration));
  void img(String id, double w, double h) => p.media[id] = MediaAsset(id: id, type: MediaType.image, path: '/$id.png', name: id, width: w, height: h);
  img('doc', 1200, 1600);
  img('img', 1200, 800);
  img('cut', 600, 1200);
  img('hand', 900, 400);
  img('flagimg', 600, 400);
  return p;
}

CommandResult run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

Layer layer(Project p, String id) => p.main.requireLayer(id);

Vector3 screen(Composition c, Layer l, double t, double x, double y) => Evaluator.worldMatrix(c, l, t).transformed3(Vector3(x, y, 0));

void main() {
  group('registry', () {
    test('every v4-evid component is registered, labelled and documented with a WHEN hint', () {
      for (final t in v4EvidTypes) {
        expect(Components.types, contains(t));
        expect(Components.label(t), isNot(t), reason: t);
        expect(commandSpec, contains('- $t {'), reason: 'command_spec documents $t');
      }
      final start = commandSpec.indexOf('v4-evid >>>'), end = commandSpec.indexOf('<<< v4-evid');
      expect(start, greaterThan(0));
      expect(end, greaterThan(start));
      expect('WHEN:'.allMatches(commandSpec.substring(start, end)).length, greaterThanOrEqualTo(v4EvidTypes.length - 1));
    });

    test('every v4-evid component builds with defaults, evaluates, and is one undo step', () {
      for (final t in v4EvidTypes) {
        final p = project();
        final before = ProjectSnapshot.take(p);
        final r = run(p, {'op': 'add_component', 'type': t, 'id': 'k', 'start': 0.5});
        expect(r.createdIds, isNotEmpty, reason: t);
        for (double time = 0; time < 9; time += 0.37) {
          Evaluator.evaluate(p.main, time);
        }
        ProjectSnapshot.restore(p, before);
        expect(ProjectSnapshot.take(p), before, reason: '$t undoes in one step');
      }
    });

    test('every v4-evid component builds without start/duration (component defaults)', () {
      for (final t in v4EvidTypes) {
        final p = project();
        run(p, {'op': 'add_component', 'type': t});
        expect(p.main.layers, isNotEmpty, reason: t);
      }
    });
  });

  group('loupe', () {
    test('a matted, magnified copy of the target keeps the lens point fixed', () {
      final p = project();
      run(p, {'op': 'add_layer', 'type': 'image', 'media': 'doc', 'id': 'page', 'start': 0, 'duration': 8, 'fit': 'none', 'position': [960, 540], 'scale': [50, 50, 100]});
      run(p, {
        'op': 'add_component', 'type': 'loupe', 'id': 'lp', 'start': 1, 'duration': 5, 'target': 'page', 'zoom': 2.5,
        'points': [[800, 400], [1100, 700]], 'dwell': 1, 'travel': 0.5,
      });
      final copy = layer(p, 'lp_zoom');
      expect(copy.matte?.layerId, 'lp_clip');
      expect(copy.mediaId, 'doc');
      expect(p.main.layers.indexOf(copy), lessThan(p.main.layers.indexOf(layer(p, 'page'))), reason: 'drawn above the page');
      final orig = layer(p, 'page');
      // While the lens rests on a point L: copy(q) = L + zoom · (orig(q) − L).
      for (final (t, lx, ly) in [(1.8, 800.0, 400.0), (3.5, 1100.0, 700.0)]) {
        final g = screen(p.main, layer(p, 'lp_g'), t, 0, 0);
        expect(g.x, closeTo(lx, 1), reason: 'lens on point at $t');
        expect(g.y, closeTo(ly, 1));
        for (final q in [[0.0, 0.0], [1200.0, 1600.0], [300.0, 900.0]]) {
          final a = screen(p.main, orig, t, q[0], q[1]);
          final b = screen(p.main, copy, t, q[0], q[1]);
          expect(b.x, closeTo(lx + 2.5 * (a.x - lx), 0.5));
          expect(b.y, closeTo(ly + 2.5 * (a.y - ly), 0.5));
        }
      }
    });

    test('a group / missing target is a clear error and leaves the project untouched', () {
      final p = project();
      run(p, {'op': 'add_component', 'type': 'flag_head', 'id': 'fh', 'start': 0, 'duration': 3});
      final before = ProjectSnapshot.take(p);
      expect(() => run(p, {'op': 'add_component', 'type': 'loupe', 'id': 'lp', 'target': 'fh_g'}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'add_component', 'type': 'loupe', 'id': 'lp', 'target': 'nope'}), throwsA(isA<CommandError>()));
      expect(ProjectSnapshot.take(p), before);
    });
  });

  group('analyzing_bar', () {
    test('percentage counts, bar grows, done label replaces the label', () {
      final p = project();
      run(p, {'op': 'add_component', 'type': 'analyzing_bar', 'id': 'ab', 'start': 0, 'duration': 4, 'time': 2, 'done': 'Match found'});
      final pct = layer(p, 'ab_pct').text!.counter!;
      expect(pct.to, 100);
      expect(pct.suffix, '%');
      final bar = layer(p, 'ab_bar').prop(Props.scale);
      expect(bar.valueAt(0.35)[0], lessThan(2));
      expect(bar.valueAt(2.4)[0], closeTo(100, 0.01));
      expect(layer(p, 'ab_label').end, closeTo(2.35, 0.01));
      expect(layer(p, 'ab_done').text!.text, 'MATCH FOUND');
    });
  });

  group('flag_head', () {
    test('drawn flag (matted parts), flag media, unknown code fallback', () {
      final p = project();
      run(p, {'op': 'add_component', 'type': 'flag_head', 'id': 'a', 'start': 0, 'duration': 4, 'person': 'cut', 'flag': 'IN', 'name': 'India', 'role': 'Delhi'});
      expect(layer(p, 'a_f0').matte?.layerId, 'a_clip');
      expect(layer(p, 'a_f0').parentId, 'a_head');
      expect(layer(p, 'a_person').mediaId, 'cut');
      expect(layer(p, 'a_name').text!.text, 'INDIA');
      expect(layer(p, 'a_plate_bg').effects.any((e) => e.type == 'paper'), isTrue);
      run(p, {'op': 'add_component', 'type': 'flag_head', 'id': 'b', 'start': 0, 'duration': 4, 'flag_media': 'flagimg', 'side': 'right'});
      expect(layer(p, 'b_flag').masks.single.shape, 'ellipse');
      expect(layer(p, 'b_g').prop(Props.position).valueAt(2)[0], greaterThan(kW * 0.6));
      run(p, {'op': 'add_component', 'type': 'flag_head', 'id': 'c', 'start': 0, 'duration': 4, 'flag': 'Atlantis'});
      expect(layer(p, 'c_code').text!.text, isNotEmpty);
    });
  });

  group('hand_prop', () {
    test('the fingertip lands on the target after the settle, then retreats', () {
      final p = project();
      run(p, {'op': 'add_layer', 'type': 'image', 'media': 'img', 'id': 'photo', 'start': 0, 'duration': 6, 'fit': 'none', 'position': [1200, 500], 'scale': [40, 40, 100]});
      run(p, {'op': 'add_component', 'type': 'hand_prop', 'id': 'h', 'start': 0, 'duration': 4, 'from': 'right', 'target': 'photo', 'hand': 'hand', 'travel': 0.7});
      final g = layer(p, 'h_g');
      expect(g.path, isNotNull);
      final at = screen(p.main, g, 0.7 + 0.36, 0, 0);
      expect(at.x, closeTo(1200, 2));
      expect(at.y, closeTo(500, 2));
      final early = screen(p.main, g, 0, 0, 0);
      expect(early.x, greaterThan(kW), reason: 'enters from the right edge');
      final late = screen(p.main, g, 3.98, 0, 0);
      expect(late.x, greaterThan(kW), reason: 'retreats');
      expect(layer(p, 'h_hand').prop(Props.scale).valueAt(0)[0], lessThan(0), reason: 'mirrored when entering from the right');
      expect(layer(p, 'h_contact').effects.any((e) => e.type == 'blur'), isTrue);
    });

    test('carry: the target rides in with the hand and ends where it was', () {
      final p = project();
      run(p, {'op': 'add_layer', 'type': 'image', 'media': 'img', 'id': 'photo', 'start': 0, 'duration': 6, 'fit': 'none', 'position': [900, 600], 'scale': [30, 30, 100]});
      run(p, {'op': 'add_component', 'type': 'hand_prop', 'id': 'h', 'start': 0, 'duration': 4, 'from': 'left', 'target': 'photo', 'at': [0.2, 0.5], 'carry': true});
      final ph = layer(p, 'photo');
      expect(ph.parentId, 'h_g');
      final settled = screen(p.main, ph, 1.06, 600, 400);
      expect(settled.x, closeTo(900, 2));
      expect(settled.y, closeTo(600, 2));
      expect(screen(p.main, ph, 0, 600, 400).x, lessThan(0), reason: 'starts off frame with the hand');
    });
  });

  group('held_photo & light_door', () {
    test('polaroid with caption swings in and settles', () {
      final p = project();
      run(p, {'op': 'add_component', 'type': 'held_photo', 'id': 'hp', 'start': 0, 'duration': 5, 'media': 'img', 'caption': 'Camp, 1971', 'from': 'left'});
      expect(layer(p, 'hp_photo').masks, hasLength(1));
      expect(layer(p, 'hp_cap').text!.fontFamily, isNotNull);
      final pos = layer(p, 'hp_g').prop(Props.position);
      expect(pos.valueAt(0)[0], lessThan(0));
      expect(pos.valueAt(1.0)[0], closeTo(kW * 0.5, kW * 0.01));
      expect(layer(p, 'hp_hand').parentId, 'hp_grip');
    });

    test('the doorway opens from a slit and the year fades up', () {
      final p = project();
      run(p, {'op': 'add_component', 'type': 'light_door', 'id': 'ld', 'start': 0, 'duration': 5, 'year': '1947', 'label': 'Partition', 'silhouette': 'cut'});
      final door = layer(p, 'ld_door').prop(Props.scale);
      expect(door.valueAt(0.25)[0], lessThan(2));
      expect(door.valueAt(2.0)[0], closeTo(100, 0.01));
      expect(layer(p, 'ld_year').text!.text, '1947');
      expect(layer(p, 'ld_figure').effects.any((e) => e.type == 'silhouette'), isTrue);
      expect(layer(p, 'ld_bd').type, LayerType.shape);
    });
  });

  group('documents', () {
    test('newspaper_page: page in a 3D precomp, highlighted readable strip', () {
      final p = project();
      run(p, {
        'op': 'add_component', 'type': 'newspaper_page', 'id': 'np', 'start': 0, 'duration': 6, 'masthead': 'THE TIMES',
        'date': 'August 15, 1947', 'headline': 'Freedom at midnight', 'photo': 'img', 'highlight': 'The flag was raised at dawn.',
        'source': 'Archive',
      });
      expect(layer(p, 'np_3d').is3D, isTrue);
      final pc = p.comps['np_pc']!;
      final q = pc.requireLayer('np_quote');
      expect(q.text!.marks.single.phrase, 'The flag was raised at dawn.');
      expect(pc.requireLayer('np_photo').effects.any((e) => e.type == 'mono'), isTrue);
      expect(pc.requireLayer('np_sheet').effects.any((e) => e.type == 'paper'), isTrue);
      final rot = layer(p, 'np_3d').prop(Props.rotation);
      expect(rot.valueAt(0)[0], greaterThan(rot.valueAt(3)[0]), reason: 'settles from a tilt');
    });

    test('newspaper_page tilt3d: false stays flat in main', () {
      final p = project();
      run(p, {'op': 'add_component', 'type': 'newspaper_page', 'id': 'np', 'start': 0, 'duration': 6, 'tilt3d': false});
      expect(p.comps['np_pc'], isNull);
      expect(layer(p, 'np_copy').shape!.rings.length, greaterThan(40), reason: 'columns of greeked copy');
    });

    test('clipboard_doc: lines highlighted one by one', () {
      final p = project();
      run(p, {
        'op': 'add_component', 'type': 'clipboard_doc', 'id': 'cb', 'start': 0, 'title': 'Findings',
        'lines': ['Engine 2 failed', 'Fuel was low', 'Radio was silent'], 'highlights': [0, 2], 'interval': 0.8,
      });
      final m0 = layer(p, 'cb_line0').text!.marks.single, m2 = layer(p, 'cb_line2').text!.marks.single;
      expect(layer(p, 'cb_line1').text!.marks, isEmpty);
      expect(m2.start - m0.start, closeTo(0.8, 1e-6));
      expect(layer(p, 'cb_bd').name, 'Desk');
      run(p, {'op': 'add_component', 'type': 'clipboard_doc', 'id': 'cg', 'start': 0, 'duration': 6, 'rows': 4, 'desk': 'none'});
      expect(p.main.layerById('cg_hl3'), isNotNull);
      expect(layer(p, 'cg_hl0').prop(Props.scale).valueAt(1.0)[0], lessThan(1));
      expect(layer(p, 'cg_hl0').prop(Props.scale).valueAt(1.5)[0], closeTo(100, 0.01));
    });

    test('web_card: web scrolls inside its window to the quote; tweet and doc build', () {
      final p = project();
      run(p, {
        'op': 'add_component', 'type': 'web_card', 'id': 'w', 'start': 0, 'duration': 6, 'title': 'Report', 'source': 'news.example.com',
        'body': 'Officials confirmed the deal was cancelled late on Friday night.', 'highlight': 'deal was cancelled', 'media': 'img',
      });
      expect(layer(p, 'w_body').matte?.layerId, 'w_view');
      expect(layer(p, 'w_copy').matte?.layerId, 'w_view');
      final sc = layer(p, 'w_scroll').prop(Props.position);
      expect(sc.valueAt(5)[1], lessThan(-1), reason: 'scrolled down to the quote');
      expect(layer(p, 'w_body').text!.marks.single.phrase, 'deal was cancelled');
      expect(layer(p, 'w_g').prop(Props.scale).valueAt(5.5)[0], greaterThan(130), reason: 'pushes in on the quote');
      run(p, {'op': 'add_component', 'type': 'web_card', 'id': 't', 'start': 0, 'duration': 6, 'kind': 'tweet', 'avatar': 'img', 'title': 'Minister'});
      expect(layer(p, 't_avatar').masks.single.shape, 'ellipse');
      run(p, {'op': 'add_component', 'type': 'web_card', 'id': 'd', 'start': 0, 'duration': 6, 'kind': 'doc', 'media': 'img', 'theme': 'dark'});
      expect(layer(p, 'd_media').parentId, 'd_clipped');
    });
  });

  group('cross_out_grid & question_marks', () {
    test('only the listed tiles get brush crosses; kept tiles lift', () {
      final p = project();
      run(p, {
        'op': 'add_component', 'type': 'cross_out_grid', 'id': 'x', 'start': 0,
        'items': ['Iran', 'Iraq', 'Syria', {'text': 'Turkey', 'media': 'img'}], 'keep': [3], 'interval': 0.5,
      });
      for (final i in [0, 1, 2]) {
        expect(p.main.layerById('x_x${i}_0'), isNotNull, reason: 'cross $i');
        expect(p.main.layerById('x_x${i}_1'), isNotNull);
      }
      expect(p.main.layerById('x_x3_0'), isNull);
      final s0 = layer(p, 'x_x0_0').start, s1 = layer(p, 'x_x1_0').start;
      expect(s1 - s0, closeTo(0.5, 1e-6));
      expect(layer(p, 'x_t3_img').parentId, 'x_t3');
      expect(layer(p, 'x_t0_card').prop(Props.opacity).valueAt(layer(p, 'x_g').end - 0.1)[0], closeTo(45, 0.5));
      final keep = layer(p, 'x_t3').prop(Props.scale);
      expect(keep.valueAt(layer(p, 'x_t3').end - 0.05)[0], closeTo(110, 0.5));
    });

    test('marks pop around the subject, extruded, mixed symbols', () {
      final p = project();
      run(p, {'op': 'add_layer', 'type': 'image', 'media': 'cut', 'id': 'man', 'start': 0, 'duration': 6, 'fit': 'none', 'position': [960, 600], 'scale': [60, 60, 100]});
      run(p, {'op': 'add_component', 'type': 'question_marks', 'id': 'q', 'start': 0, 'duration': 4, 'subject': 'man', 'count': 5, 'symbol': 'mix'});
      final glyphs = [for (int i = 0; i < 5; i++) layer(p, 'q_q${i}_glyph')];
      expect(glyphs.map((g) => g.text!.text).toSet(), {'?', '!'});
      expect(glyphs.every((g) => g.text!.extrude > 0), isTrue);
      for (int i = 0; i < 5; i++) {
        final s = screen(p.main, layer(p, 'q_q$i'), 2, 0, 0);
        expect(s.y, lessThan(600 + 1200 * 0.6 / 2), reason: 'around / above the subject, not under it');
      }
    });
  });

  testWidgets('v4-evid components render without errors', (tester) async {
    final p = project(w: 960, h: 540, duration: 30);
    var t = 0.0;
    for (final ty in v4EvidTypes) {
      final extra = switch (ty) {
        'newspaper_page' => {'headline': 'War ends', 'highlight': 'The treaty was signed today.'},
        'web_card' => {'highlight': 'quoted passage'},
        'light_door' => {'year': '1947', 'label': 'Partition'},
        'flag_head' => {'name': 'India'},
        'held_photo' => {'caption': 'Camp'},
        _ => const <String, dynamic>{},
      };
      run(p, {'op': 'add_component', 'type': ty, 'id': 'r_$ty', 'start': t, 'duration': 2.5, ...extra});
      t += 2.5;
    }
    for (double time = 0.3; time < t; time += 0.8) {
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: FittedBox(child: CompositionCanvas(project: p, time: time, draft: true))),
      ));
      expect(tester.takeException(), isNull, reason: 'at $time');
    }
  });
}
