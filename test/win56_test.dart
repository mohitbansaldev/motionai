// win-56: export memory, going on with an export, full screen, Claude bridge.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/engine/heavy_layers.dart';
import 'package:motionai/core/engine/part_key.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/remote/mcp_protocol.dart';
import 'package:motionai/remote/mcp_server.dart';
import 'package:motionai/remote/remote_export.dart';
import 'package:motionai/remote/remote_tools.dart';
import 'package:motionai/services/export_resume.dart';
import 'package:motionai/services/project_storage.dart';
import 'package:motionai/state/editor_controller.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';
import 'package:motionai/ui/preview/fullscreen_preview.dart';
import 'package:motionai/ui/preview/fx/export_cache.dart';

class _Mem extends ProjectStorage {
  @override
  Future<void> save(Project p) async {}
  @override
  Future<void> saveVersion(Project p, String why) async {}
}

class _Host implements RemoteHost {
  _Host(this.open);
  EditorController? open;
  RemoteExport? exported;
  @override
  EditorController? get editor => open;
  @override
  ProjectStorage get storage => _Mem();
  @override
  String get screen => 'editor';
  @override
  Future<EditorController> showProject(Project p) async => open!;
  @override
  Future<void> closeProject() async {}
  @override
  Future<Uint8List> renderPng(EditorController c, double time, int width) async => Uint8List(0);
  @override
  Future<void> showExport(EditorController c, RemoteExport r) async => exported = r;
  @override
  Future<List<MediaAsset>> importPaths(EditorController c, List<String> paths, List<String> errors) async => [];
  @override
  Future<Map<String, dynamic>> resolveLibrary(EditorController c, Map<String, dynamic> values) async => values;
  @override
  void projectsChanged() {}
}

Project _project({double w = 1920, double h = 1080}) =>
    Project(id: 'p56', name: 'Scene', main: Composition(id: 'main', name: 'Main', width: w, height: h, fps: 30, duration: 40));
void _run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);
void _solid(Project p, String id, double start, double dur, {String color = '#406080', Map<String, dynamic> more = const {}}) =>
    _run(p, {'op': 'add_layer', 'type': 'solid', 'id': id, 'name': id, 'color': color, 'start': start, 'duration': dur, ...more});

Future<ByteData> _frame(WidgetTester tester, Project p, double t, GlobalKey key) async {
  await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
          alignment: Alignment.topLeft,
          child: RepaintBoundary(
              key: key,
              child: SizedBox(width: 50, height: 25, child: FittedBox(child: CompositionCanvas(project: p, time: t, videoFrames: const {})))))));
  late ByteData d;
  await tester.runAsync(() async {
    final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 4);
    d = (await img.toByteData())!;
    img.dispose();
  });
  return d;
}

void main() {
  group('pieces of an export', () {
    Project scene() {
      final p = _project();
      _solid(p, 'a', 0, 10);
      _solid(p, 'b', 20, 10);
      p.media['m'] = MediaAsset(id: 'm', name: 'hit', type: MediaType.audio, path: 'x.wav', width: 0, height: 0, duration: 5);
      _run(p, {'op': 'add_layer', 'type': 'audio', 'id': 's', 'media': 'm', 'start': 1, 'duration': 2});
      _run(p, {'op': 'add_comp', 'id': 'C', 'width': 400, 'height': 400, 'duration': 10});
      _run(p, {'op': 'add_layer', 'in_comp': 'C', 'type': 'solid', 'id': 'c1', 'color': '#ff0000', 'duration': 10});
      _run(p, {'op': 'add_layer', 'type': 'comp', 'comp': 'C', 'id': 'cl', 'start': 20, 'duration': 10});
      return p;
    }

    String key(Project p, double a, double b) => PartKey.text(p, a, b, '1080');

    test('saving, opening, renaming and sound do not change them', () {
      final p = scene();
      final first = key(p, 0, 10), last = key(p, 20, 30);
      final q = Project.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
      expect(key(q, 0, 10), first);
      expect(key(q, 20, 30), last);
      q.name = 'Other name';
      q.main.layerById('a')!.name = 'renamed';
      _run(q, {'op': 'update_layer', 'layer': 's', 'start': 5});
      _run(q, {'op': 'set_property', 'target': 's', 'prop': 'volume', 'value': 20});
      expect(key(q, 0, 10), first);
    });

    test('an edit changes only the pieces it is seen in', () {
      final p = scene();
      final first = key(p, 0, 10), last = key(p, 20, 30);
      _run(p, {'op': 'set_property', 'target': 'c1', 'in_comp': 'C', 'prop': 'opacity', 'value': 50});
      expect(key(p, 0, 10), first);
      expect(key(p, 20, 30), isNot(last));
      _run(p, {'op': 'set_property', 'target': 'a', 'prop': 'opacity', 'value': 50});
      expect(key(p, 0, 10), isNot(first));
    });

    test('other settings are other pieces', () {
      final p = scene();
      expect(PartKey.text(p, 0, 10, '1080'), isNot(PartKey.text(p, 0, 10, '720')));
    });
  });

  test('the note of a running export survives; a lost graphics context is known', () {
    const n = ExportNote(project: 'p1', name: 'X', fps: 30, from: 2, encoder: 'h264_nvenc', tries: 1, auto: true, percent: 63);
    final b = ExportNote.parse(jsonEncode(n.toJson()))!;
    expect([b.project, b.fps, b.from, b.to, b.encoder, b.tries, b.auto, b.percent], ['p1', 30, 2, null, 'h264_nvenc', 1, true, 63]);
    expect(ExportNote.parse('nonsense'), isNull);
    expect(isGraphicsLost(Exception('Failed to bind the render context.')), isTrue);
    expect(isGraphicsLost(Exception('disk full')), isFalse);
  });

  testWidgets('curves on a layer far larger than the video: same picture, drawn once', (tester) async {
    Future<(ByteData, int)> draw({required bool export}) async {
      final p = _project(w: 200, h: 100);
      _solid(p, 'bg', 0, 20, color: '#203040', more: {'width': 200, 'height': 100, 'position': [100, 50, 0]});
      _solid(p, 'big', 0, 20, color: '#806040', more: {'width': 100, 'height': 50, 'position': [130, 60, 0]});
      _run(p, {'op': 'set_property', 'target': 'big', 'prop': 'scale', 'value': [850, 850, 100]});
      _run(p, {'op': 'set_property', 'target': 'big', 'prop': 'opacity', 'value': 60});
      _run(p, {
        'op': 'add_effect', 'layer': 'big', 'effect': 'curves',
        'params': {'master': [0, 20, 60, 90, 100]},
      });
      final key = GlobalKey();
      final made = EffectPicture.made;
      ExportFreeze.enabled = export;
      late ByteData d;
      for (int i = 0; i < 8; i++) {
        d = await _frame(tester, p, 1 + i / 30, key);
      }
      ExportFreeze.enabled = false;
      await tester.pumpWidget(const SizedBox());
      return (d, EffectPicture.made - made);
    }

    final (a, _) = await draw(export: false);
    final (b, made) = await draw(export: true);
    expect(made, lessThan(6), reason: 'the picture is kept while nothing changes');
    for (final (x, y) in const [(20, 20), (100, 50), (180, 90)]) {
      final o = (y * 200 + x) * 4;
      for (int i = 0; i < 3; i++) {
        expect(b.getUint8(o + i), closeTo(a.getUint8(o + i), 2), reason: 'pixel $x,$y');
      }
    }
  });

  test('a heavy layer is found, a normal one is not', () {
    final p = _project();
    _solid(p, 'normal', 0, 10, more: {'width': 1920, 'height': 1080});
    _solid(p, 'huge', 0, 10, more: {'width': 1920, 'height': 1080});
    for (final id in ['normal', 'huge']) {
      _run(p, {'op': 'add_effect', 'layer': id, 'effect': 'blur', 'params': {'amount': 5}});
    }
    _run(p, {'op': 'set_property', 'target': 'huge', 'prop': 'scale', 'value': [850, 850, 100]});
    final h = HeavyLayers.at(p, p.main, 1);
    expect([for (final x in h) x.$1], ['huge']);
    expect(h.single.$2, closeTo(8.5, 0.1));
  });

  testWidgets('full screen really shows the picture', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = _project();
    _solid(p, 'green', 0, 40, color: '#00FF00', more: {'width': 1920, 'height': 1080});
    final c = EditorController(p, _Mem());
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(home: Builder(builder: (context) => TextButton(onPressed: () => FullscreenPreview.open(context, c), child: const Text('go'))))));
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    late int rgba;
    await tester.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
      rgba = (await img.toByteData())!.getUint32((300 * img.width + 800) * 4);
      img.dispose();
    });
    expect(rgba >> 8, 0x00FF00);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1)); // Windows: the window goes back a moment later
    c.dispose();
  });

  group('Claude bridge', () {
    test('a port held by an old MotionAI: the next one is used', () async {
      final tried = <int>[];
      final got = await startOnFreePort((port) async {
        tried.add(port);
        if (port < 7822) throw const SocketException('in use');
        return port;
      }, 7820);
      expect(got, 7822);
      expect(tried, [7820, 7821, 7822]);
      await expectLater(startOnFreePort((_) async => throw const SocketException('no'), 7820, tries: 3), throwsA(isA<SocketException>()));
    });

    test('a call for another project does nothing', () async {
      final c = EditorController(_project(), _Mem());
      final host = _Host(c);
      final t = RemoteTools(host);
      final add = [{'op': 'add_layer', 'type': 'solid', 'id': 'x', 'color': '#ffffff'}];
      final bad = await t.callTool('run_commands', {'project': 'other', 'commands': add});
      expect(bad.isError, isTrue);
      expect(c.project.main.layers, isEmpty);
      expect((await t.callTool('export_video', {'project': 'other'})).isError, isTrue);
      expect(host.exported, isNull);
      expect((await t.callTool('run_commands', {'project': 'p56', 'commands': add})).isError, isFalse);
      expect((await t.callTool('export_video', {'project': 'Scene'})).isError, isFalse);
      expect(host.exported, isNotNull);
      c.dispose();
    });

    test('calls of one group are one undo step and are marked', () async {
      final c = EditorController(_project(), _Mem());
      final t = RemoteTools(_Host(c));
      Future<McpToolResult> add(String id, [String? group]) => t.callTool('run_commands', {
            'commands': [{'op': 'add_layer', 'type': 'solid', 'id': id, 'color': '#ffffff'}],
            'group': ?group,
          });
      await add('before');
      await add('g1', 'shot');
      await add('g2', 'shot');
      await add('g3', 'shot');
      expect(c.undoDepth, 2);
      expect(c.touchedByClaude('g3'), isTrue);
      expect(c.touchedByClaude('nobody'), isFalse);
      c.undo();
      expect([for (final l in c.project.main.layers) l.id], ['before']);
      c.dispose();
    });
  });
}
