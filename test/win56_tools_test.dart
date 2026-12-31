// win-56: build_shot, joins, light preview, graph editor, auto sound, library
// tiles, moving camera samples, graphics memory, picture quality check, Flow
// picture into the project.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart' hide Easing;
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/engine/evaluator.dart';
import 'package:motionai/core/engine/joins.dart';
import 'package:motionai/core/model/anim_prop.dart';
import 'package:motionai/core/model/easing.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/core/presets/scene3d.dart';
import 'package:motionai/library/asset_library.dart';
import 'package:motionai/library/flow_to_project.dart';
import 'package:motionai/library/image_clean.dart';
import 'package:motionai/library/library_ops.dart';
import 'package:motionai/platform/win_gpu_memory.dart';
import 'package:motionai/platform/windows_ai/image_io.dart';
import 'package:motionai/remote/scene_check.dart';
import 'package:motionai/services/project_storage.dart';
import 'package:motionai/state/editor_controller.dart';
import 'package:motionai/ui/audio/auto_sound_dialog.dart';
import 'package:motionai/ui/library/library_common.dart';
import 'package:motionai/ui/panels/move_tiles.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';
import 'package:motionai/ui/preview/layer_view.dart';
import 'package:motionai/ui/preview/preview_quality.dart';
import 'package:motionai/ui/timeline/curve_strip.dart';
import 'package:motionai/ui/timeline/graph_pane.dart';
import 'package:motionai/ui/timeline/timeline_media.dart';
import 'package:motionai/ui/timeline/timeline_view.dart';

class _MemStorage extends ProjectStorage {
  @override
  Future<void> save(Project p) async {}
}

Project _project() => Project(id: 'p', name: 'P', main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 20));
CommandResult _run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);
void _solid(Project p, String id, double w, double h, {double start = 0, double dur = 20}) =>
    _run(p, {'op': 'add_layer', 'type': 'solid', 'id': id, 'width': w, 'height': h, 'color': '#808080', 'start': start, 'duration': dur});

/// left, top, right, bottom on screen.
List<double> _box(Project p, String id, double t) {
  final q = Evaluator.evaluate(p.main, t).firstWhere((i) => i.layer.id == id).corners();
  final xs = [for (final v in q) v.x]..sort(), ys = [for (final v in q) v.y]..sort();
  return [xs.first, ys.first, xs.last, ys.last];
}

void main() {
  group('build_shot', () {
    final camera = [
      {'t': 0, 'position': [960, 500, -2600], 'poi': [960, 540, 0]},
      {'t': 4, 'position': [1100, 500, -2200], 'poi': [960, 540, 0], 'ease': 'ease_in_out'},
    ];

    test('sizes and places are what is seen in the first frame', () {
      final p = _project();
      _solid(p, 'a', 400, 800);
      _solid(p, 'b', 1000, 500);
      _run(p, {
        'op': 'build_shot', 'start': 2, 'duration': 4,
        'camera': [{'t': 0, 'position': [960, 540, -2600], 'poi': [960, 540, 0]}, {'t': 4, 'position': [960, 540, -2300], 'poi': [960, 540, 0]}],
        'layers': [
          {'layer': 'a', 'at': [600, 500], 'height': 520, 'distance': 1800},
          {'layer': 'b', 'at': [1300, 300], 'width': 300, 'distance': 4200},
        ],
      });
      final a = _box(p, 'a', 2), b = _box(p, 'b', 2);
      expect(a[3] - a[1], closeTo(520, 1));
      expect((a[0] + a[2]) / 2, closeTo(600, 1));
      expect((a[1] + a[3]) / 2, closeTo(500, 1));
      expect(b[2] - b[0], closeTo(300, 1));
      expect((b[0] + b[2]) / 2, closeTo(1300, 1));
      // Nearer layer grows faster when the camera moves in.
      final a2 = _box(p, 'a', 5.9), b2 = _box(p, 'b', 5.9);
      expect((a2[3] - a2[1]) / 520, greaterThan((b2[2] - b2[0]) / 300));
    });

    test('feet stay on the floor, wherever the camera goes', () {
      final p = _project();
      _solid(p, 'man', 300, 900);
      final r = _run(p, {
        'op': 'build_shot', 'duration': 4, 'camera': camera, 'floor_y': 900,
        'layers': [{'layer': 'man', 'at': [700, 820], 'height': 400, 'on_floor': true}],
      });
      final m = p.main.requireLayer('man');
      final pos = m.prop('position').staticValue, s = m.prop('scale').staticValue;
      expect(pos[1] + 900 * s[1] / 100 / 2, closeTo(900, 0.01));
      expect(_box(p, 'man', 0)[3], closeTo(820, 3));
      expect(r.log.join('\n'), contains('feet on the floor'));
      expect(() => _run(p, {'op': 'build_shot', 'duration': 4, 'camera': camera, 'floor_y': 900, 'layers': [{'layer': 'man', 'at': [700, 100], 'on_floor': true}]}),
          throwsA(isA<CommandError>()));
    });

    test('a backdrop covers the frame during the whole move', () {
      final p = _project();
      _solid(p, 'sky', 1920, 1080);
      _run(p, {'op': 'build_shot', 'duration': 4, 'camera': camera, 'layers': [{'layer': 'sky', 'distance': 5000, 'width': 1920, 'cover': true}]});
      for (double t = 0; t < 4; t += 0.25) {
        final b = _box(p, 'sky', t);
        expect(b[0], lessThanOrEqualTo(1), reason: '$t');
        expect(b[1], lessThanOrEqualTo(1), reason: '$t');
        expect(b[2], greaterThanOrEqualTo(1919), reason: '$t');
        expect(b[3], greaterThanOrEqualTo(1079), reason: '$t');
      }
    });

    test('focus goes from layer to layer; new layers from media; clear errors', () {
      final p = _project();
      p.media['m'] = MediaAsset(id: 'm', type: MediaType.image, path: '/m.png', name: 'pic', width: 500, height: 1000);
      _solid(p, 'wire', 2000, 1000);
      _run(p, {
        'op': 'build_shot', 'duration': 4, 'camera': [camera.first],
        'layers': [{'layer': 'wire', 'distance': 700, 'width': 2300}, {'layer': 'guard', 'media': 'm', 'at': [900, 600], 'height': 700, 'distance': 3000}],
        'focus': [{'t': 0, 'layer': 'wire'}, {'t': 2, 'layer': 'guard'}], 'aperture': 12,
      });
      final f = p.main.camera.prop('focus');
      expect(f.valueAt(0)[0], closeTo(700, 30));
      expect(f.valueAt(2)[0], closeTo(3000, 60));
      expect(p.main.requireLayer('guard').mediaId, 'm');
      expect(p.main.requireLayer('guard').duration, 4);
      expect(() => _run(p, {'op': 'build_shot', 'layers': [{'layer': 'nobody'}]}), throwsA(isA<CommandError>().having((e) => e.message, 'message', contains('nobody'))));
      expect(() => _run(p, {'op': 'build_shot', 'layers': [{'layer': 'wire', 'distance': 5}]}), throwsA(isA<CommandError>()));
    });

    test('says when the camera flies through something', () {
      final p = _project();
      _solid(p, 'w', 1920, 1080);
      final r = _run(p, {
        'op': 'build_shot', 'duration': 3,
        'camera': [{'t': 0, 'position': [960, 540, -2600], 'poi': [960, 540, 4000]}, {'t': 3, 'position': [960, 540, -100], 'poi': [960, 540, 4000]}],
        'layers': [{'layer': 'w', 'distance': 1000}],
      });
      expect(r.log.join('\n'), contains('WARNING'));
    });
  });

  test('joins: where one picture takes over from the next', () {
    final p = _project();
    _solid(p, 'bg', 100, 100);
    for (int i = 0; i < 4; i++) {
      _solid(p, 's$i', 100, 100, start: i * 3.0, dur: 3);
    }
    _run(p, {'op': 'add_layer', 'type': 'text', 'id': 't', 'text': 'x', 'start': 4, 'duration': 2});
    expect(Joins.of(p.main), [3.0, 6.0, 9.0]);
    expect(Joins.of(p.main, from: 4, to: 7), [6.0]);
    expect(Joins.looks(3, 1 / 30, 20), [2.75, closeTo(3 - 1 / 30, 1e-9), 3.0, 3.25]);
  });

  test('graphics memory from typeperf', () {
    const out = '\r\n"(PDH-CSV 4.0)","\\\\PC\\GPU Process Memory(pid_12_luid_0x0_phys_0)\\Dedicated Usage","\\\\PC\\GPU Process Memory(pid_12_luid_0x1_phys_0)\\Dedicated Usage"\r\n'
        '"12/30/2026 11:05:01.123","1073741824.000000","524288000.000000"\r\nExiting, please wait...\r\n';
    expect(WinGpuMemory.parse(out), 1524);
    expect(WinGpuMemory.parse('Error: No valid counters.\r\n'), isNull);
    expect(WinGpuMemory.parse('"12/30/2026 11:05:01.123"," "'), isNull);
  });

  group('light preview', () {
    tearDown(() => PreviewQuality.instance.mode = PreviewRes.auto);

    test('small pictures at half size', () {
      expect(LayerView.draftImageSize, 1280);
      PreviewQuality.instance.mode = PreviewRes.light;
      expect(LayerView.draftImageSize, 640);
      expect(PreviewQuality.instance.factor(playing: true), 0.5);
    });

    testWidgets('heavy looks rest while it plays and are back when it stops', (tester) async {
      PreviewQuality.instance.mode = PreviewRes.light;
      final p = _project();
      _solid(p, 'a', 400, 400);
      _run(p, {'op': 'add_effect', 'layer': 'a', 'effect': 'curves', 'params': {'master': [0, 12, 50, 88, 100]}});
      Future<int> depth(bool playing, {bool draft = true}) async {
        await tester.pumpWidget(Directionality(
            textDirection: TextDirection.ltr,
            child: Center(child: SizedBox(width: 480, height: 270, child: FittedBox(child: CompositionCanvas(project: p, time: 1, videoFrames: const {}, draft: draft, playing: playing))))));
        await tester.pump();
        return find.descendant(of: find.byType(LayerView), matching: find.byWidgetPredicate((_) => true)).evaluate().length;
      }

      final still = await depth(false), moving = await depth(true);
      expect(moving, lessThan(still));
      expect(await depth(false), still);
      PreviewQuality.instance.mode = PreviewRes.full;
      expect(await depth(true), greaterThan(moving));
    });
  });

  group('graph editor', () {
    test('sums', () {
      final p = AnimProp([0], keyframes: [Keyframe(0, [0], easing: Easing.linear), Keyframe(1, [100], easing: Easing.linear), Keyframe(2, [100])]);
      final (lo, hi) = GraphMath.range(p);
      expect(lo, closeTo(-15, 1e-6));
      expect(hi, closeTo(115, 1e-6));
      expect(GraphMath.keyTime(p, 1, 5, 0.1), closeTo(1.9, 1e-9));
      expect(GraphMath.keyTime(p, 1, 0.52, 0.1), closeTo(0.5, 1e-9));
      expect(GraphMath.handles(Easing.bezierCurve(0.1, 0.2, 0.3, 0.4)), (0.1, 0.2, 0.3, 0.4));
      expect(GraphMath.hasHandles(const Easing(EaseType.hold)), isFalse);
    });

    testWidgets('drag a key and a handle on the timeline; one undo step each', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 340));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(() => TimelineOptions.instance.setGraph(false));
      final p = _project();
      _solid(p, 'a', 100, 100);
      _run(p, {'op': 'set_keyframe', 'target': 'a', 'prop': 'opacity', 'time': 1, 'value': 0, 'ease': 'linear'});
      _run(p, {'op': 'set_keyframe', 'target': 'a', 'prop': 'opacity', 'time': 5, 'value': 100});
      final c = EditorController(p, _MemStorage());
      addTearDown(c.dispose);
      c.select('a');
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: TimelineView(controller: c, onLayerMenu: (_) {}))));
      expect(find.byType(GraphPane), findsNothing);
      TimelineOptions.instance.setGraph(true);
      await tester.pump();
      expect(find.byType(GraphPane), findsOneWidget);
      expect(find.text('opacity'), findsOneWidget);

      // 80 px per second from x = 132; the pane is 340 − 28 high.
      const h = 312.0 - CurveStrip.height; // win-60: the ready-made curves above it
      AnimProp now() => c.comp.requireLayer('a').prop('opacity');
      Offset at(double t, double v) => Offset(132 + t * 80, 28 + CurveStrip.height + GraphPaneState.y(v, GraphMath.range(now()), h));
      Future<void> drag(Offset a, Offset b) async {
        final g = await tester.startGesture(a, kind: PointerDeviceKind.mouse);
        await tester.pump();
        await g.moveTo(Offset.lerp(a, b, 0.5)!);
        await tester.pump();
        await g.moveTo(b);
        await tester.pump();
        await g.up();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await drag(at(5, 100), at(6, 60));
      expect(now().keyframes, hasLength(2));
      expect(now().keyframes.last.time, closeTo(6, 0.05));
      expect(now().keyframes.last.value[0], closeTo(60, 3));
      c.undo();
      await tester.pump();
      expect(now().keyframes.last.time, 5);
      expect(now().keyframes.last.value[0], 100);

      // The chosen (last) key's incoming handle: at 2/3, 2/3 of a linear move.
      final from = at(1 + 4 * 2 / 3, 100 * 2 / 3);
      await drag(from, at(1 + 4 * 0.5, 100));
      final e = now().keyframes.first.easing;
      expect(e.type, EaseType.bezier);
      expect(e.x2, closeTo(0.5, 0.03));
      expect(e.y2, closeTo(1, 0.05));

      // Right click takes a key out.
      await tester.tapAt(at(5, 100), buttons: 2, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 400));
      expect(now().keyframes, hasLength(1));
    });
  });

  group('auto sound', () {
    Project scene() {
      final p = _project();
      _solid(p, 'a', 400, 400);
      _run(p, {'op': 'set_keyframe', 'target': 'a', 'prop': 'position', 'time': 2, 'value': [-400, 540, 0]});
      _run(p, {'op': 'set_keyframe', 'target': 'a', 'prop': 'position', 'time': 2.5, 'value': [960, 540, 0]});
      return p;
    }

    test('the plan changes nothing in the project', () {
      final c = EditorController(scene(), _MemStorage());
      addTearDown(c.dispose);
      final before = c.project.toJson().toString();
      final (lines, error) = AutoSoundDialog.plan(c, 'rich', true);
      expect(error, isNull);
      expect(lines, isNotEmpty);
      expect(lines.every((l) => RegExp(r'^\d').hasMatch(l)), isTrue);
      expect(c.project.toJson().toString(), before);
      final (few, _) = AutoSoundDialog.plan(c, 'subtle', false);
      expect(few.length, lessThanOrEqualTo(lines.length));
    });

    testWidgets('the window lists the sounds; more or fewer', (tester) async {
      final c = EditorController(scene(), _MemStorage());
      addTearDown(c.dispose);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: AutoSoundDialog(c: c))));
      expect(find.textContaining('sounds:'), findsOneWidget);
      await tester.tap(find.text('Many'));
      await tester.pump();
      expect(find.textContaining('sounds:'), findsOneWidget);
      expect(find.text('Add the sound'), findsOneWidget);
    });
  });

  group('camera samples', () {
    test('every move really moves the sample scene', () {
      for (final m in Scene3D.moves) {
        final comp = MoveTiles.scene(m);
        String look(double t) => [for (final i in Evaluator.evaluate(comp, t)) for (final v in i.corners()) '${v.x.round()},${v.y.round()}'].join(' ');
        expect(look(0.1), isNot(look(MoveTiles.seconds - 0.1)), reason: m);
      }
    });

    testWidgets('they move, then rest; a tap picks one', (tester) async {
      String? picked;
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: MoveTiles(onPick: (m) => picked = m, intensity: 0.5, direction: 'right')))));
      double at() => tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((w) => w.painter).whereType<MovePainter>().first.time.value;
      final start = at();
      await tester.pump(const Duration(milliseconds: 200));
      expect(at(), isNot(start));
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      final rest = at();
      await tester.pump(const Duration(milliseconds: 300));
      expect(at(), rest);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(Scene3D.moveLabel('orbit')));
      expect(picked, 'orbit');
      await tester.pumpWidget(const SizedBox());
    });
  });

  test('library badge says when a picture is small', () {
    LibraryAsset a(double w, {bool alpha = false}) => LibraryAsset(id: 'x', type: MediaType.image, file: 'x.png', name: 'x', width: w, height: 500, transparent: alpha);
    expect(LibUi.sizeLabel(a(640)), '640 × 500 · small');
    expect(LibUi.sizeLabel(a(640, alpha: true)), '640 × 500');
    expect(LibUi.sizeLabel(a(1920)), '1920 × 500');
  });

  test('check_scene: a picture shown far larger than it is', () {
    final p = _project();
    for (final (id, w) in [('low', 400.0), ('ok', 1920.0)]) {
      p.media[id] = MediaAsset(id: id, type: MediaType.image, path: '/$id.png', name: id, width: w, height: w * 9 / 16);
      _run(p, {'op': 'add_layer', 'type': 'image', 'id': 'l$id', 'media': id, 'fit': 'cover', 'duration': 5});
    }
    final soft = SceneCheck.run(p, p.main, fileExists: (_) => true).where((i) => i.kind == 'soft_picture').toList();
    expect(soft.map((i) => i.layers.single), ['llow']);
    expect(soft.single.severity, 'warning');
    expect(soft.single.message, contains('4.8×'));
    // Zoomed in later: found at the zoom, not at the start.
    _run(p, {'op': 'remove_layer', 'layer': 'llow'});
    _run(p, {'op': 'set_keyframe', 'target': 'lok', 'prop': 'scale', 'time': 0, 'value': [100, 100, 100]});
    _run(p, {'op': 'set_keyframe', 'target': 'lok', 'prop': 'scale', 'time': 4, 'value': [180, 180, 100]});
    final late = SceneCheck.run(p, p.main, fileExists: (_) => true).where((i) => i.kind == 'soft_picture').single;
    expect(late.severity, 'info');
    expect(late.time, greaterThan(2));
  });

  group('Flow picture into the project', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('win56flow'));
    tearDown(() => tmp.deleteSync(recursive: true));

    /// A red subject (40 × 60) on Flow green, off centre.
    Rgba shot() {
      final d = Uint8List(200 * 160 * 4);
      for (int i = 0; i < 200 * 160; i++) {
        final x = i % 200, y = i ~/ 200;
        final on = x >= 100 && x < 140 && y >= 50 && y < 110;
        d.setAll(i * 4, on ? [200, 60, 50, 255] : [20, 200, 70, 255]);
      }
      return Rgba(200, 160, d);
    }

    test('green goes, the picture is cut to the subject, it is ready in the project', () async {
      Directory('${tmp.path}/in').createSync();
      ImageIo.writePng('${tmp.path}/in/char_guard.png', shot());
      final lib = await AssetLibrary.open(Directory('${tmp.path}/lib'));
      final r = await LibraryOps.importFolder(lib, {'path': '${tmp.path}/in', 'green_screen': 'auto', 'trim': true});
      expect(r['green_screen_keyed'], 1);
      final c = EditorController(_project(), _MemStorage());
      addTearDown(c.dispose);
      Directory('${tmp.path}/media').createSync();
      final got = await FlowToProject.add(c, r, library: lib, mediaDir: '${tmp.path}/media');
      expect(got.single['transparent'], isTrue);
      expect(got.single['width'], inInclusiveRange(38, 48));
      expect(got.single['height'], inInclusiveRange(58, 68));
      final m = c.project.media['${got.single['media']}']!;
      expect(File(m.path).existsSync(), isTrue);
      final im = ImageIo.readUpright(m.path);
      expect(im.width, got.single['width']);
      // Straight into a shot.
      expect(c.tryRun({'op': 'build_shot', 'duration': 3, 'layers': [{'layer': 'guard', 'media': m.id, 'at': [960, 600], 'height': 500}]}), isNull);
      final b = _box(c.project, 'guard', 0);
      expect(b[3] - b[1], closeTo(500, 1));
    });

    test('without trim the picture keeps its size', () {
      final im = shot();
      expect(ImageClean.trimClear(im), same(im));
      final s = ImageClean.detectScreen(im)!;
      expect(ImageClean.trimClear(ImageClean.keyScreen(im, s)).width, lessThan(60));
    });
  });
}

