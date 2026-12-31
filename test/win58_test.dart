// win-58: marker jumps, the scrub bars and the player's own bar.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/services/project_storage.dart';
import 'package:motionai/state/editor_controller.dart';
import 'package:motionai/state/marker_nav.dart';
import 'package:motionai/ui/editor_screen.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';
import 'package:motionai/ui/preview/fullscreen_preview.dart';
import 'package:motionai/ui/preview/player_bar.dart';
import 'package:motionai/ui/theme.dart';
import 'package:motionai/ui/timeline/scrub_bar.dart';
import 'package:motionai/ui/timeline/timeline_view.dart';

class _Mem extends ProjectStorage {
  @override
  Future<void> save(Project p) async {}
  @override
  Future<void> saveVersion(Project p, String why) async {}
}

Project _project() {
  final p = Project(id: 'p58', name: 'Acts', main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 100));
  for (final m in [(30.0, 'ACT 2', '#FB8C00'), (0.0, 'ACT 1', '#E53935'), (60.0, 'ACT 3', '#43A047')]) {
    EditCommands.runAtomic(p, {'op': 'add_marker', 'time': m.$1, 'label': m.$2, 'color': m.$3});
  }
  EditCommands.runAtomic(p, {'op': 'add_layer', 'type': 'solid', 'id': 's', 'color': '#406080', 'start': 0, 'duration': 100});
  EditCommands.runAtomic(p, {'op': 'add_marker', 'time': 45, 'label': 'inside', 'layer': 's'});
  return p;
}

void main() {
  test('jumping between markers', () {
    final c = EditorController(_project(), _Mem());
    expect([for (final m in c.compMarkers) m.label], ['ACT 1', 'ACT 2', 'ACT 3']);
    expect(c.jumpMarker(-1), isFalse);
    expect(c.jumpMarker(1), isTrue);
    expect(c.time, 30);
    c.jumpMarker(1);
    expect(c.time, 60);
    expect(c.jumpMarker(1), isFalse);
    expect(c.time, 60);
    c.seek(59);
    expect(c.markerAt(c.time)!.label, 'ACT 2');
    c.jumpMarker(-1);
    expect(c.time, 30);
    c.jumpMarker(-1);
    expect(c.time, 0);
    c.dispose();
  });

  testWidgets('the bar: press, drag, snap to a marker', (tester) async {
    tester.view.physicalSize = const Size(1200, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = EditorController(_project(), _Mem());
    await tester.pumpWidget(MaterialApp(home: Align(alignment: Alignment.topLeft, child: SizedBox(width: 1018, child: ScrubBar(c: c)))));
    await tester.tapAt(const Offset(9 + 800, 15));
    await tester.pump();
    expect(c.time, closeTo(80, 0.05));
    await tester.tapAt(const Offset(9 + 303, 15)); // 3 px beside ACT 2
    await tester.pump();
    expect(c.time, 30);
    final g = await tester.startGesture(const Offset(9 + 400, 15), kind: PointerDeviceKind.mouse);
    for (int i = 1; i <= 10; i++) {
      await g.moveTo(Offset(409.0 + i * 50, 15));
      await tester.pump();
    }
    expect(c.time, closeTo(90, 0.05));
    await g.moveTo(const Offset(5000, 15));
    await tester.pump();
    expect(c.time, 100);
    await g.moveTo(const Offset(-50, 15));
    await tester.pump();
    expect(c.time, 0);
    await g.up();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('editor: keys, buttons, both bars and full screen', (tester) async {
    tester.view.physicalSize = const Size(1600, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: MA.theme(), home: EditorScreen(project: _project(), storage: _Mem())));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    final bars = tester.widgetList<ScrubBar>(find.byType(ScrubBar)).toList();
    expect(bars.length, 2, reason: 'one on the player, one above the timeline');
    final c = bars.first.c;
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    expect(c.time, 30);
    await tester.tap(find.byTooltip('Next marker (Page Down)').last);
    await tester.pump(const Duration(milliseconds: 50));
    expect(c.time, 60);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
    expect(c.time, 30);

    // The player's bar comes with the mouse.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(HoverPlayerBar)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final player = find.descendant(of: find.byType(HoverPlayerBar), matching: find.byType(ScrubBar));
    final box = tester.getRect(player);
    await tester.tapAt(Offset(box.left + 9 + (box.width - 18) * 0.5, box.center.dy));
    await tester.pump(const Duration(milliseconds: 50));
    expect(c.time, closeTo(50, 0.2));
    expect(c.selectedLayer, isNull, reason: 'a press on the bar is not a press on the picture');

    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(FullscreenPreview), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pump();
    expect(c.time, 60);
    final full = tester.getRect(find.descendant(of: find.byType(FullscreenPreview), matching: find.byType(ScrubBar)));
    await tester.tapAt(Offset(full.left + 9 + (full.width - 18) * 0.8, full.center.dy));
    await tester.pump(const Duration(milliseconds: 50));
    expect(c.time, closeTo(80, 0.2));
    expect(c.playing, isFalse);

    // win-60: the picture runs in full screen too, not only the sound.
    double shown() => tester.widget<CompositionCanvas>(find.descendant(of: find.byType(FullscreenPreview), matching: find.byType(CompositionCanvas))).time;
    c.seek(10);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(c.playing, isTrue);
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(c.time, closeTo(11, 0.15));
    expect(shown(), closeTo(c.time, 0.01));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(c.playing, isFalse);
    // Opened while playing, and still playing after going back.
    c.play();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final back = c.time;
    await tester.pump(const Duration(milliseconds: 500));
    expect(c.time, greaterThan(back + 0.3));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final before = c.time;
    await tester.pump(const Duration(milliseconds: 500));
    expect(c.time, greaterThan(before + 0.3));
    c.pause();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(FullscreenPreview), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('win-60: the whole of a long video fits when zoomed all the way out', (tester) async {
    final p = _project();
    p.main.duration = 840;
    final c = EditorController(p, _Mem());
    final key = GlobalKey<TimelineViewState>();
    await tester.pumpWidget(MaterialApp(theme: MA.theme(), home: Scaffold(body: SizedBox(width: 800, height: 300, child: TimelineView(key: key, controller: c, onLayerMenu: (_) {})))));
    await tester.pump();
    final t = key.currentState!;
    for (var i = 0; i < 40; i++) {
      t.zoomBy(0.8); // Ctrl + wheel
    }
    await tester.pump();
    expect(840 * t.pxPerSec, lessThanOrEqualTo(800 - 132), reason: 'the end is inside the window');
    final wheel = t.pxPerSec;
    t.setZoomLevel(1);
    t.setZoomLevel(0); // the magnifying glass slider
    await tester.pump();
    expect(t.pxPerSec, closeTo(wheel, 0.001));
    expect(t.zoomLevel.value, closeTo(0, 0.001));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
