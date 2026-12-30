// win-56: picture sizes, mattes, the separate export process.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/engine/decode_sizes.dart';
import 'package:motionai/core/engine/evaluator.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/remote/remote_export.dart';
import 'package:motionai/remote/remote_jobs.dart';
import 'package:motionai/services/export_process.dart';
import 'package:motionai/services/export_resume.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';
import 'package:motionai/ui/preview/fx/export_cache.dart';
import 'package:motionai/ui/preview/fx/offscreen.dart';

Project _project({double w = 1920, double h = 1080}) =>
    Project(id: 'p', name: 'P', main: Composition(id: 'main', name: 'Main', width: w, height: h, fps: 30, duration: 20));
void _run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);
void _image(Project p, String id, {List<double> scale = const [100, 100, 100]}) {
  p.media[id] = MediaAsset(id: id, type: MediaType.image, path: '/$id.png', name: id, width: 2560, height: 1440);
  _run(p, {'op': 'add_layer', 'type': 'image', 'id': 'l$id', 'media': id, 'fit': 'none', 'duration': 10});
  _run(p, {'op': 'set_property', 'target': 'l$id', 'prop': 'scale', 'value': scale});
}

/// A program of this machine that plays the export process.
Future<Process> _sh(String script) => Process.start('bash', ['-c', script]);

void main() {
  group('decode sizes', () {
    test('a small picture is small in memory, a zoom keeps its largest size', () {
      final p = _project();
      _image(p, 'small', scale: [10, 10, 100]);
      _image(p, 'zoom', scale: [10, 10, 100]);
      _run(p, {'op': 'set_keyframe', 'target': 'lzoom', 'prop': 'scale', 'time': 1, 'value': [10, 10, 100]});
      _run(p, {'op': 'set_keyframe', 'target': 'lzoom', 'prop': 'scale', 'time': 5, 'value': [90, 90, 100]});
      final s = DecodeSizes.of(p, 0, 20);
      expect(s['/small.png'], 384); // 256 px on screen × 1.5
      expect(s['/zoom.png'], greaterThanOrEqualTo(2560 * 0.9 * 1.5));
      expect(DecodeSizes.of(p, 0, 20, out: 2)['/small.png'], 768, reason: '4K export');
    });

    test('nested comps multiply; a lens keeps the full size', () {
      final p = _project();
      _run(p, {'op': 'add_comp', 'id': 'C', 'width': 1920, 'height': 1080, 'duration': 20});
      _run(p, {'op': 'open_comp', 'comp': 'C'});
      _image(p, 'in', scale: [20, 20, 100]);
      _run(p, {'op': 'open_comp', 'comp': 'main'});
      _run(p, {'op': 'add_layer', 'type': 'comp', 'comp': 'C', 'id': 'cl'});
      _run(p, {'op': 'set_property', 'target': 'cl', 'prop': 'scale', 'value': [50, 50, 100]});
      _image(p, 'lens', scale: [10, 10, 100]);
      _run(p, {'op': 'add_effect', 'layer': 'llens', 'effect': 'lens_distortion'});
      final s = DecodeSizes.of(p, 0, 20);
      expect(s['/in.png'], 384);
      expect(s.containsKey('/lens.png'), isFalse);
    });
  });

  group('mattes', () {
    Future<ByteData> frame(WidgetTester tester, Project p, double t, GlobalKey key) async {
      await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
              child: RepaintBoundary(
                  key: key, child: SizedBox(width: 200, height: 100, child: CompositionCanvas(project: p, time: t, videoFrames: const {}))))));
      late ByteData d;
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
        d = (await img.toByteData())!;
        img.dispose();
      });
      return d;
    }

    Project scene(Map<String, dynamic> matte, {bool inverse = false}) {
      final p = _project(w: 200, h: 100);
      _run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'bg', 'width': 200, 'height': 100, 'color': '#0000FF', 'position': [100, 50, 0]});
      _run(p, {'op': 'add_layer', 'id': 'k', 'position': [70, 45, 0], ...matte});
      _run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'w', 'width': 200, 'height': 100, 'color': '#00FF00', 'position': [100, 50, 0]});
      _run(p, {'op': 'update_layer', 'layer': 'w', 'matte': {'layer': 'k', 'mode': inverse ? 'inverse' : 'alpha'}});
      return p;
    }

    int px(ByteData d, int x, int y) => d.getUint32((y * 200 + x) * 4) >> 8;

    test('only a plain box is a clip', () {
      RenderItem item(Project p) => Evaluator.evaluate(p.main, 1).firstWhere((i) => i.layer.id == 'w').matte!;
      const solid = {'type': 'solid', 'width': 40, 'height': 30, 'color': '#FFFFFF'};
      expect(CompositionCanvas.boxMatte(item(scene(solid))), const Rect.fromLTRB(50, 30, 90, 60));
      final turned = scene(solid);
      _run(turned, {'op': 'set_property', 'target': 'k', 'prop': 'rotation', 'value': [0, 0, 20]});
      expect(CompositionCanvas.boxMatte(item(turned)), isNull);
      final soft = scene(solid);
      _run(soft, {'op': 'set_property', 'target': 'k', 'prop': 'opacity', 'value': 50});
      expect(CompositionCanvas.boxMatte(item(soft)), isNull);
      expect(CompositionCanvas.boxMatte(item(scene({'type': 'shape', 'kind': 'ellipse', 'width': 40, 'height': 40, 'fill': '#FFFFFF'}))), isNull);
    });

    testWidgets('a still round matte keeps its picture and cuts right', (tester) async {
      ExportFreeze.enabled = true;
      addTearDown(() => ExportFreeze.enabled = false);
      final p = scene({'type': 'shape', 'kind': 'ellipse', 'width': 40, 'height': 40, 'fill': '#FFFFFF'});
      final key = GlobalKey();
      final before = RenderMatteComposite.reused;
      late ByteData d;
      for (int i = 0; i < 6; i++) {
        d = await frame(tester, p, 1 + i / 30, key);
      }
      expect(RenderMatteComposite.reused, greaterThan(before));
      expect(px(d, 70, 45), 0x00FF00);
      expect(px(d, 53, 28), 0x0000FF, reason: 'corner outside the circle');
      expect(px(d, 150, 80), 0x0000FF);
      // It moves: drawn again at once.
      _run(p, {'op': 'set_property', 'target': 'k', 'prop': 'position', 'value': [150, 60, 0]});
      d = await frame(tester, p, 1.3, key);
      expect(px(d, 150, 60), 0x00FF00);
      expect(px(d, 70, 45), 0x0000FF);
    });
  });

  group('separate export', () {
    late Directory temp;
    final launched = <List<String>>[];
    setUp(() async {
      temp = await Directory.systemTemp.createTemp('win56');
      launched.clear();
      ExportProcess.poll = const Duration(milliseconds: 30);
    });
    tearDown(() => temp.delete(recursive: true));

    void script(String Function(String dir, int n) of) => ExportProcess.launch = (args) {
          launched.add(args);
          return _sh(of(args[1], launched.length));
        };
    String status(Map<String, dynamic> j) => "'${jsonEncode(j)}'";
    RemoteExport ask() => RemoteExport(job: RemoteJobs().start('export'), fileName: 'a.mp4', encoder: 'h264_nvenc', from: 2);

    test('runs, reports, ends', () async {
      script((d, _) => 'echo ${status({'state': 'running', 'frame': 20, 'percent': 40})} > $d/status.json; sleep 0.3; '
          'echo ${status({'state': 'done', 'file': 'C:/v/a.mp4', 'percent': 100})} > $d/status.json');
      final r = ask();
      final seen = <int>{};
      final t = Timer.periodic(const Duration(milliseconds: 20), (_) => seen.add(ExportProcess.current.value?.percent ?? 0));
      expect(await ExportProcess.run(_project(), r, temp: temp), isTrue);
      t.cancel();
      expect(seen, contains(40));
      expect(r.job.state, 'done');
      expect((r.job.result as Map)['file'], 'C:/v/a.mp4');
      expect(launched.single.first, '--export');
      expect(r.job.background, isTrue);
    }, skip: Platform.isWindows);

    test('dies in the middle: started again, with the same settings; the editor lives', () async {
      script((d, n) => n == 1
          ? 'echo ${status({'state': 'running', 'frame': 900, 'percent': 60})} > $d/status.json; sleep 0.2; exit $exportRestartCode'
          : 'cp $d/settings.json ${temp.path}/used.json; echo ${status({'state': 'done', 'file': 'b.mp4'})} > $d/status.json');
      final r = ask();
      expect(await ExportProcess.run(_project(), r, temp: temp), isTrue);
      expect(launched, hasLength(2));
      expect(r.job.state, 'done');
      final used = ExportNote.parse(File('${temp.path}/used.json').readAsStringSync())!;
      expect([used.tries, used.from, used.encoder, used.fileName], [1, 2, 'h264_nvenc', 'a.mp4']);
    }, skip: Platform.isWindows);

    test('keeps dying: stops after three tries and says where', () async {
      script((d, _) => 'echo ${status({'state': 'running', 'frame': 900, 'at_seconds': 83, 'on_screen': 'cell'})} > $d/status.json; sleep 0.1; exit $exportRestartCode');
      final r = ask();
      expect(await ExportProcess.run(_project(), r, temp: temp), isTrue);
      expect(launched, hasLength(1 + ExportProcess.maxRestarts));
      expect(r.job.state, 'failed');
      expect(r.job.error, allOf(contains('83'), contains('cell')));
    }, skip: Platform.isWindows);

    test('never starts: the caller exports inside the app', () async {
      script((_, _) => 'exit 1');
      final r = ask();
      expect(await ExportProcess.run(_project(), r, temp: temp), isFalse);
      expect(r.job.running, isTrue);
      ExportProcess.launch = (_) async => throw const ProcessException('x', []);
      expect(await ExportProcess.run(_project(), ask(), temp: temp), isFalse);
    }, skip: Platform.isWindows);

    test('cancel reaches the process', () async {
      script((d, _) => 'while [ ! -f $d/cancel ]; do echo ${status({'state': 'running', 'frame': 5})} > $d/status.json; sleep 0.05; done; '
          'echo ${status({'state': 'cancelled'})} > $d/status.json');
      final r = ask();
      final run = ExportProcess.run(_project(), r, temp: temp);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      r.job.onCancel!();
      expect(await run, isTrue);
      expect(r.job.state, 'cancelled');
    }, skip: Platform.isWindows);
  });
}
