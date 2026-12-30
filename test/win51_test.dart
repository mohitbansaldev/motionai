// win-51: tracks timeline, part export, mix levels, versions.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/audio/mix_levels.dart';
import 'package:motionai/audio/pcm_source.dart';
import 'package:motionai/audio/voice_marks.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/engine/precomp.dart';
import 'package:motionai/core/engine/track_layout.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/services/project_storage.dart';
import 'package:motionai/state/editor_controller.dart';
import 'package:motionai/ui/editor_screen.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';
import 'package:motionai/ui/preview/fullscreen_preview.dart';
import 'package:motionai/ui/preview/player_bar.dart';
import 'package:motionai/ui/preview/fx/export_cache.dart';
import 'package:motionai/ui/theme.dart';
import 'package:motionai/ui/timeline/timeline_view.dart';

class _MemStorage extends ProjectStorage {
  @override
  Future<void> save(Project p) async {}
}

Project _project() => Project(
      id: 'p51',
      name: 'Scene',
      main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 20),
    );
void _run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);
void _solid(Project p, String id, double start, double dur, {String color = '#406080'}) =>
    _run(p, {'op': 'add_layer', 'type': 'solid', 'id': id, 'name': id, 'color': color, 'start': start, 'duration': dur});

Project _scene() {
  final p = _project();
  for (int i = 0; i < 3; i++) {
    p.media['m$i'] = MediaAsset(id: 'm$i', name: ['voice over', 'music sad', 'whoosh'][i], type: MediaType.audio, path: 'none$i.wav', width: 0, height: 0, duration: 60);
  }
  _solid(p, 'bg', 0, 20);
  for (int i = 0; i < 5; i++) {
    _solid(p, 'shot$i', i * 4.0, 4);
  }
  _run(p, {'op': 'add_layer', 'type': 'text', 'id': 'title', 'text': 'NORTH KOREA', 'start': 2, 'duration': 5});
  _run(p, {'op': 'set_keyframe', 'target': 'title', 'prop': 'opacity', 'time': 2, 'value': 0});
  _run(p, {'op': 'set_keyframe', 'target': 'title', 'prop': 'opacity', 'time': 3, 'value': 100});
  _run(p, {'op': 'add_layer', 'type': 'text', 'id': 'title2', 'text': '20 KERNELS', 'start': 9, 'duration': 6});
  _run(p, {'op': 'add_layer', 'type': 'audio', 'id': 'vo', 'name': 'VOICE narration', 'media': 'm0', 'start': 0, 'duration': 20});
  _run(p, {'op': 'add_layer', 'type': 'audio', 'id': 'mu', 'name': 'MUSIC tension', 'media': 'm1', 'start': 0, 'duration': 12});
  _run(p, {'op': 'add_layer', 'type': 'audio', 'id': 'mu2', 'name': 'MUSIC sad', 'media': 'm1', 'start': 12, 'duration': 8});
  for (int i = 0; i < 8; i++) {
    _run(p, {'op': 'add_layer', 'type': 'audio', 'id': 'fx$i', 'name': 'SFX hit $i', 'media': 'm2', 'start': i * 2.3, 'duration': 1.2});
  }
  return p;
}

void main() {
  group('tracks', () {
    test('clips that never play together share a track; order is kept', () {
      final p = _scene();
      final t = TrackLayout.tracks(p, p.main.layers);
      expect([for (final x in t) x.label], ['V3', 'V2', 'V1', 'A1', 'A2', 'A3']);
      expect(t[2].layers.single.id, 'bg');
      expect(t[1].layers, hasLength(5));
      expect({for (final l in t[0].layers) l.id}, {'title', 'title2'});
      expect(t[3].kind, 'voice');
      expect(t[4].layers, hasLength(2));
      expect(t[5].layers, hasLength(8));
    });

    test('a clip is always above everything it covers', () {
      final rnd = math.Random(5);
      final p = _project();
      for (int i = 0; i < 60; i++) {
        _solid(p, 'r$i', rnd.nextDouble() * 15, 0.5 + rnd.nextDouble() * 4);
        p.main.requireLayer('r$i').track = rnd.nextInt(4);
      }
      final lanes = TrackLayout.videoLanes(p.main.layers);
      final l = p.main.layers;
      for (int a = 0; a < l.length; a++) {
        for (int b = a + 1; b < l.length; b++) {
          if (TrackLayout.overlaps(l[a], l[b])) expect(lanes[l[a].id]!, greaterThan(lanes[l[b].id]!));
        }
      }
    });

    test('dropping a clip on a track puts it there', () {
      final p = _scene();
      final shot = p.main.requireLayer('shot1');
      shot.track = 3;
      _run(p, {'op': 'reorder_layer', 'layer': 'shot1', 'index': TrackLayout.indexForLane(p.main.layers, shot, 3)});
      final lanes = TrackLayout.videoLanes(p.main.layers);
      expect(lanes['shot1'], 3);
      expect(lanes['shot1']!, greaterThan(lanes['title']!));
      final copy = Project.fromJson(p.toJson());
      expect(copy.main.requireLayer('shot1').track, 3, reason: 'saved with the project');
    });

    testWidgets('timeline: click, drag and header work on tracks', (tester) async {
      final p = _scene();
      final c = EditorController(p, _MemStorage());
      final key = GlobalKey<TimelineViewState>();
      await tester.pumpWidget(MaterialApp(
          theme: MA.theme(),
          home: Scaffold(body: SizedBox(width: 800, height: 400, child: TimelineView(key: key, controller: c, onLayerMenu: (_) {})))));
      key.currentState!.zoomToFit();
      await tester.pump();
      key.currentState!.setZoomLevel(0.5);
      expect(key.currentState!.pxPerSec, closeTo(80, 0.1));
      key.currentState!.setZoomLevel(1);
      expect(key.currentState!.pxPerSec, closeTo(800, 0.1));
      key.currentState!.zoomToFit();
      expect(key.currentState!.zoomLevel.value, inInclusiveRange(0.0, 0.5));
      await tester.pump();
      final px = key.currentState!.pxPerSec;
      Offset at(double t, double y) => Offset(132 + t * px, y);
      // Rows: ruler 28, camera 26, V3 46, V2 46, V1 46.
      const v3 = 28 + 26 + 23.0, v2 = v3 + 46;
      await tester.tapAt(at(5, v2));
      await tester.pump();
      expect(c.selectedLayerId, 'shot1');
      await tester.dragFrom(at(5, v2), Offset(0.0, -60), kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(TrackLayout.videoLanes(c.comp.layers)['shot1']!, greaterThan(1), reason: 'moved up');
      expect(c.canUndo, isTrue);
      c.undo();
      await tester.pump();
      expect(TrackLayout.videoLanes(c.comp.layers)['shot1'], 1);
      await tester.tapAt(const Offset(120, v2));
      await tester.pump();
      expect(c.comp.requireLayer('shot2').visible, isFalse, reason: 'eye in the track header');
      await tester.tapAt(const Offset(120, v2));
      await tester.pump();
      expect(c.comp.requireLayer('shot2').visible, isTrue);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
  });

  test('a part of the sound for a part export', () {
    final clips = [
      {'path': 'a', 'start': 2.0, 'sourceIn': 1.0, 'duration': 6.0, 'speed': 2.0, 'volume': 1.0, 'envelope': [[2.0, 0.0], [8.0, 1.0]]},
      {'path': 'b', 'start': 20.0, 'sourceIn': 0.0, 'duration': 1.0, 'speed': 1.0, 'volume': 1.0},
    ];
    final out = Precomp.audioPart(clips, 4, 3);
    expect(out, hasLength(1));
    expect(out.single['start'], 0);
    expect(out.single['sourceIn'], 5);
    expect(out.single['duration'], 3);
    expect(out.single['envelope'], [[-2.0, 0.0], [4.0, 1.0]]);
  });

  test('mix levels: a tone at half volume is 6 dB lower, only where it plays', () {
    final tone = Float32List.fromList([for (int i = 0; i < MixLevels.rate * 4; i++) math.sin(i * 0.2)]);
    final bus = Float32List(MixLevels.rate * 4);
    MixLevels.mixInto(bus, {'start': 1.0, 'sourceIn': 0.0, 'duration': 2.0, 'speed': 1.0, 'volume': 0.5}, PcmBuffer(tone, MixLevels.rate));
    double rms(double a, double b) {
      var s = 0.0;
      final i0 = (a * MixLevels.rate).round(), i1 = (b * MixLevels.rate).round();
      for (int i = i0; i < i1; i++) {
        s += bus[i] * bus[i];
      }
      return math.sqrt(s / (i1 - i0));
    }

    expect(rms(0, 1), 0);
    expect(rms(1, 3), closeTo(0.5 / math.sqrt2, 0.01));
    expect(rms(3.01, 4), 0);
  });

  test('voice lines are split at pauses', () {
    const rate = 16000;
    final x = Float32List(rate * 6);
    void talk(double a, double b) {
      for (int i = (a * rate).round(); i < (b * rate).round(); i++) {
        x[i] = 0.3 * math.sin(i * 0.15) * (0.6 + 0.4 * math.sin(i * 0.002));
      }
    }

    talk(0.5, 1.5);
    talk(1.7, 2.4); // a short breath: the same line
    talk(3.2, 4.8);
    final l = VoiceMarks.lines(x, rate);
    expect(l, hasLength(2));
    expect(l[0].$1, closeTo(0.5, 0.05));
    expect(l[0].$2, closeTo(2.4, 0.05));
    expect(l[1].$1, closeTo(3.2, 0.05));
  });

  testWidgets('export: a still comp is drawn once, a changed one again', (tester) async {
    final p = _project();
    p.main
      ..width = 200
      ..height = 100;
    _run(p, {'op': 'add_comp', 'id': 'C', 'width': 200, 'height': 100, 'duration': 20});
    for (int i = 0; i < 14; i++) {
      _run(p, {'op': 'add_layer', 'in_comp': 'C', 'type': 'solid', 'id': 'c$i', 'width': 200, 'height': 100, 'color': '#00FF00', 'position': [100, 50, 0]});
    }
    _run(p, {'op': 'add_layer', 'in_comp': 'C', 'type': 'solid', 'id': 'late', 'width': 200, 'height': 100, 'color': '#FF0000', 'position': [100, 50, 0], 'start': 10, 'duration': 5});
    _run(p, {'op': 'add_layer', 'type': 'comp', 'comp': 'C', 'id': 'cl', 'position': [100, 50, 0]});
    ExportFreeze.enabled = true;
    addTearDown(() => ExportFreeze.enabled = false);
    final key = GlobalKey();
    Future<int> frame(double t) async {
      await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                  key: key,
                  child: SizedBox(width: 50, height: 25, child: FittedBox(child: CompositionCanvas(project: p, time: t, videoFrames: const {})))))));
      late int c;
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 4);
        final d = (await img.toByteData())!;
        c = d.getUint32((50 * img.width + 100) * 4);
        img.dispose();
      });
      return c >> 8;
    }

    final before = RenderExportFreeze.reused;
    for (int i = 0; i < 6; i++) {
      expect(await frame(1 + i / 30), 0x00FF00);
    }
    expect(RenderExportFreeze.reused, greaterThan(before));
    expect(await frame(10.5), 0xFF0000, reason: 'a new layer shows at once');
    expect(await frame(16), 0x00FF00);
  });

  testWidgets('full screen shows the picture over the open editor', (tester) async {
    tester.view.physicalSize = const Size(1600, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: MA.theme(), home: EditorScreen(project: _scene(), storage: _MemStorage())));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Full screen (F)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.byType(FullscreenPreview), findsOneWidget);
    expect(find.descendant(of: find.byType(FullscreenPreview), matching: find.byType(CompositionCanvas)), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.byType(FullscreenPreview), findsNothing);
    await tester.tap(find.byTooltip('Maximise the timeline'));
    await tester.pump();
    await tester.tap(find.byTooltip('Minimise the timeline'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('screenshot of the editor (artifact)', (tester) async {
    Future<void> font(String family, String path) async {
      final f = File(path);
      if (!f.existsSync()) return;
      final l = FontLoader(family)..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      await l.load();
    }

    await tester.runAsync(() async {
      final dir = Directory('assets/fonts/inter');
      if (dir.existsSync()) {
        for (final f in dir.listSync()) {
          if (f.path.endsWith('.ttf')) await font('Inter', f.path);
        }
      }
      final root = Platform.environment['FLUTTER_ROOT'];
      if (root != null) await font('MaterialIcons', '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    });
    tester.view.physicalSize = const Size(1600, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = _scene();
    for (final m in [(0, 'ACT 1', '#E53935'), (6, 'ACT 2', '#FB8C00'), (13, 'ACT 3', '#43A047')]) {
      _run(p, {'op': 'add_marker', 'time': m.$1, 'label': m.$2, 'color': m.$3});
    }
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(debugShowCheckedModeBanner: false, theme: MA.theme(), home: EditorScreen(project: p, storage: _MemStorage()))));
    await tester.pump(const Duration(milliseconds: 300));
    final box = tester.getTopLeft(find.byType(TimelineView));
    await tester.tapAt(box + const Offset(700, 28 + 26 + 46 + 23));
    await tester.pump(const Duration(milliseconds: 300));
    tester.takeException();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse); // win-58: the player's bar
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(HoverPlayerBar)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byKey(key), matchesGoldenFile('shots/editor.png'));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byKey(key), matchesGoldenFile('shots/fullscreen.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }, skip: Platform.environment['MOTIONAI_SHOTS'] != '1');
}
