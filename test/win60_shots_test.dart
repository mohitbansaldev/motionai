// win-60: pictures of the new looks and buttons (only where MOTIONAI_SHOTS=1).
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Easing;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/services/project_storage.dart';
import 'package:motionai/ui/editor_screen.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';
import 'package:motionai/ui/preview/player_bar.dart';
import 'package:motionai/ui/theme.dart';
import 'package:motionai/ui/timeline/timeline_media.dart';

class _Mem extends ProjectStorage {
  @override
  Future<void> save(Project p) async {}
  @override
  Future<void> saveVersion(Project p, String why) async {}
}

void main() {
  final skip = Platform.environment['MOTIONAI_SHOTS'] != '1';
  late Directory tmp;

  Future<Project> scene() async {
    // A head-and-shoulders cut-out and a place, drawn here.
    final man = img.Image(width: 900, height: 760, numChannels: 4);
    img.fill(man, color: img.ColorRgba8(0, 0, 0, 0));
    img.fillCircle(man, x: 450, y: 250, radius: 170, color: img.ColorRgba8(150, 110, 90, 255), antialias: true);
    for (int y = 430; y < 760; y++) {
      final h = (330 * math.sqrt(math.min(1.0, (y - 420) / 150))).round();
      img.drawLine(man, x1: 450 - h, y1: y, x2: 450 + h, y2: y, color: img.ColorRgba8(40, 46, 66, 255));
    }
    final place = img.Image(width: 1920, height: 1080);
    for (final px in place) {
      final v = 90 + (40 * math.sin(px.x / 90)).round() + (px.y ~/ 60).isEven.hashCode % 7;
      px.setRgb(v, v + 6, v + 14);
    }
    final p = Project(id: 's', name: 'Looks', main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 12));
    for (final (n, i) in [('man', man), ('place', place)]) {
      File('${tmp.path}/$n.png').writeAsBytesSync(img.encodePng(i));
      p.media[n] = MediaAsset(id: n, type: MediaType.image, path: '${tmp.path}/$n.png', name: n, width: i.width.toDouble(), height: i.height.toDouble());
    }
    EditCommands.runAtomic(p, {'op': 'batch', 'commands': [
      {'op': 'add_layer', 'type': 'image', 'id': 'bg', 'name': 'Place', 'media': 'place', 'start': 0, 'duration': 12},
      {'op': 'add_layer', 'type': 'image', 'id': 'man', 'name': 'The Fixer', 'media': 'man', 'fit': 'none', 'position': [620, 740, 0], 'start': 0, 'duration': 12},
      {'op': 'add_layer', 'type': 'shape', 'kind': 'star', 'id': 'star', 'width': 340, 'height': 340, 'fill': '#2A3140', 'position': [1300, 320, 0], 'start': 0, 'duration': 12},
      {'op': 'add_layer', 'type': 'shape', 'kind': 'rect', 'id': 'card', 'width': 620, 'height': 260, 'fill': '#E9DFC8', 'position': [1400, 780, 0], 'start': 0, 'duration': 12},
      {'op': 'my_look', 'layers': ['bg']},
      {'op': 'glow_behind', 'layer': 'man'},
      {'op': 'edge_light', 'layers': ['star', 'card']},
      {'op': 'set_keyframe', 'target': 'man', 'prop': 'position', 'time': 0, 'value': [300, 740, 0], 'ease': 's_curve'},
      {'op': 'set_keyframe', 'target': 'man', 'prop': 'position', 'time': 3, 'value': [620, 740, 0], 'ease': 'arrive_drift'},
      {'op': 'set_keyframe', 'target': 'man', 'prop': 'position', 'time': 8, 'value': [700, 740, 0]},
      {'op': 'add_source', 'text': 'The Daily Harbour, 1961'},
    ]});
    return p;
  }

  setUp(() => tmp = Directory.systemTemp.createTempSync('shots60'));

  Future<void> fonts() async {
    for (final (family, file) in [('Inter', 'inter/Inter-VariableFont_opsz_wght.ttf'), ('Oswald', 'oswald/Oswald-VariableFont_wght.ttf')]) {
      await (FontLoader(family)..addFont(rootBundle.load('assets/fonts/$file'))).load();
    }
    final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)))).load();
  }

  testWidgets('looks', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late Project p;
    await tester.runAsync(() async {
      await fonts();
      p = await scene();
    });
    const key = Key('shot');
    for (final t in [3.0, 4.1]) {
      await tester.pumpWidget(MaterialApp(home: RepaintBoundary(key: key, child: CompositionCanvas(project: p, time: t))));
      await tester.runAsync(() async {
        for (final m in p.media.values) {
          await precacheImage(FileImage(File(m.path)), tester.element(find.byKey(key)));
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      await expectLater(find.byKey(key), matchesGoldenFile('shots/looks_${(t * 10).round()}.png'));
    }
    await tester.pumpWidget(const SizedBox());
  }, skip: skip);

  testWidgets('editor with the buttons and the curves', (tester) async {
    tester.view.physicalSize = const Size(1700, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late Project p;
    await tester.runAsync(() async {
      await fonts();
      p = await scene();
    });
    const key = Key('shot');
    await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(debugShowCheckedModeBanner: false, theme: MA.theme(), home: EditorScreen(project: p, storage: _Mem()))));
    await tester.pump(const Duration(milliseconds: 400));
    final c = tester.widgetList<PlayerBar>(find.byType(PlayerBar)).first.c;
    c.select('man');
    c.seek(4);
    TimelineOptions.instance.setGraph(true);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(HoverPlayerBar)));
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    }
    await tester.pump();
    await expectLater(find.byKey(key), matchesGoldenFile('shots/editor60.png'));
    TimelineOptions.instance.setGraph(false);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }, skip: skip);
}
