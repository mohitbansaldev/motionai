// v4-ui: design tokens, reusable widgets, command palette, shortcut map,
// workspaces, render progress card and the timeline polish.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/model/layer.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/services/project_storage.dart';
import 'package:motionai/state/editor_controller.dart';
import 'package:motionai/ui/common.dart';
import 'package:motionai/ui/design/command_palette.dart';
import 'package:motionai/ui/design/fuzzy.dart';
import 'package:motionai/ui/design/render_progress_card.dart';
import 'package:motionai/ui/design/shortcuts.dart';
import 'package:motionai/ui/design/tokens.dart';
import 'package:motionai/ui/design/widgets.dart';
import 'package:motionai/ui/design/workspaces.dart';
import 'package:motionai/ui/theme.dart';
import 'package:motionai/ui/timeline/timeline_view.dart';

class _MemStorage extends ProjectStorage {
  @override
  Future<void> save(Project p) async {}
}

Project newProject() => Project(
      id: 'p1',
      name: 'UI',
      main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 10),
    );

void run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

/// A themed app with [child] in the middle of an 800 × 600 screen.
Widget host(Widget child) => MaterialApp(theme: MA.theme(), home: Scaffold(body: Center(child: child)));

void main() {
  group('tokens', () {
    test('four elevation steps over the canvas, each one distinct', () {
      expect(MElevation.steps.length, 4);
      expect({MElevation.canvas, ...MElevation.steps}.length, 5);
      expect(MElevation.level(0), MElevation.canvas);
      expect(MElevation.level(1), MElevation.e1);
      expect(MElevation.level(4), MElevation.e4);
      expect(MElevation.level(9), MElevation.e4);
    });

    test('every layer type has its own colour and layerColor reads the tokens', () {
      final colours = {for (final t in LayerType.values) MLayer.color(t)};
      expect(colours.length, LayerType.values.length);
      for (final t in LayerType.values) {
        expect(layerColor(t), MLayer.color(t));
      }
      expect(MLayer.video, MA.layerVideo);
      expect(MLayer.camera, MA.layerCamera);
    });

    test('durations read naturally', () {
      expect(mFormatDuration(0), '0 s');
      expect(mFormatDuration(42), '42 s');
      expect(mFormatDuration(65), '1 m 05 s');
      expect(mFormatDuration(3723), '1 h 02 m');
      expect(mFormatDuration(-3), '0 s');
    });
  });

  group('fuzzy search', () {
    test('no match gives null, an empty query matches everything', () {
      expect(mFuzzyScore('zzz', 'Duplicate layer'), isNull);
      expect(mFuzzyScore('', 'Duplicate layer'), 0);
    });

    test('a substring beats scattered letters; every term must match', () {
      final sub = mFuzzyScore('dupl', 'Duplicate layer');
      final scattered = mFuzzyScore('dplc', 'Duplicate layer');
      expect(sub, isNotNull);
      expect(scattered, isNotNull);
      expect(sub!, greaterThan(scattered!));
      expect(mFuzzyScore('layer dupl', 'Duplicate layer'), isNotNull);
      expect(mFuzzyScore('layer zzz', 'Duplicate layer'), isNull);
    });

    test('rank puts the best hit first and keeps order without a query', () {
      const items = ['Remove layer', 'Split layer at the playhead', 'Add solid layer'];
      expect(mFuzzyRank<String>('', items, (s) => s), items);
      expect(mFuzzyRank<String>('split', items, (s) => s), ['Split layer at the playhead']);
      expect(mFuzzyRank<String>('layer', items, (s) => s).length, 3);
      expect(mFuzzyRank<String>('layer', items, (s) => s, limit: 2).length, 2);
    });
  });

  group('shortcut map', () {
    test('ids are unique and the palette shortcut is documented', () {
      final ids = {for (final s in MShortcuts.all) s.id};
      expect(ids.length, MShortcuts.all.length);
      expect(MShortcuts.keysOf('palette'), 'Ctrl+K');
      expect(MShortcuts.keysOf('nope'), isNull);
      for (final s in MShortcuts.all) {
        expect(MShortcuts.categories.contains(s.category), isTrue, reason: s.id);
      }
    });

    test('search finds by label and by key', () {
      expect(MShortcuts.search('split').first.id, 'split');
      expect(MShortcuts.search('ctrl+k').first.id, 'palette');
      expect(MShortcuts.search('').length, MShortcuts.all.length);
    });

    test('legacy rows the map does not know are kept under More', () {
      final merged = MShortcuts.merged(const [
        ('Space', 'Play / pause'),
        ('M', 'Add a marker at the playhead'),
      ]);
      expect(merged.length, MShortcuts.all.length + 1);
      expect(merged.last.keys, 'M');
      expect(merged.last.category, MShortcuts.more);
    });
  });

  group('workspaces', () {
    test('five presets with valid dock tabs; unknown ids fall back to Edit', () {
      expect([for (final w in MWorkspaces.all) w.label], ['Edit', 'Animate', 'Maps', 'Colour', 'Audio']);
      for (final w in MWorkspaces.all) {
        expect(w.tab, inInclusiveRange(0, 4));
        expect(w.timeline, greaterThanOrEqualTo(150));
      }
      expect(MWorkspaces.byId('maps').tab, MWorkspaces.tabCamera);
      expect(MWorkspaces.byId('colour').tab, MWorkspaces.tabEffects);
      expect(MWorkspaces.byId('nope').id, 'edit');
      expect(MWorkspaces.byId(null).id, 'edit');
    });
  });

  group('palette defaults', () {
    test('op labels are human', () {
      expect(EditorPalette.opLabel('reorder_layer'), 'Reorder layer');
      expect(EditorPalette.opLabel('make_3d'), 'Make 3D');
      expect(EditorPalette.opLabel('split_layer'), 'Split layer at the playhead');
    });

    test('defaults follow the Add panel; layer ops need a layer', () {
      expect(EditorPalette.defaultCommand('add_layer', time: 2), {'op': 'add_layer', 'type': 'text', 'text': 'Your Title', 'start': 2.0});
      expect(EditorPalette.defaultCommand('duplicate_layer', time: 0), isNull);
      expect(EditorPalette.defaultCommand('duplicate_layer', time: 0, layer: 'L1'), {'op': 'duplicate_layer', 'layer': 'L1'});
      expect(EditorPalette.defaultCommand('split_layer', time: 1.5, layer: 'L1'), {'op': 'split_layer', 'layer': 'L1', 'time': 1.5});
      expect(EditorPalette.defaultCommand('parallax_rig', time: 0), isNull);
      expect(EditorPalette.defaultCommand('parallax_rig', time: 0, stack: const ['bg', 'fg'])!['layers'], ['bg', 'fg']);
      expect(EditorPalette.defaultCommand('set_keyframe', time: 0, layer: 'L1'), isNull);
    });

    test('default commands run on a real project', () {
      final p = newProject();
      run(p, EditorPalette.defaultCommand('add_layer', time: 0)!);
      expect(p.main.layers.length, 1);
      final id = p.main.layers.first.id;
      run(p, EditorPalette.defaultCommand('animate_in', time: 0, layer: id)!);
      run(p, EditorPalette.defaultCommand('duplicate_layer', time: 0, layer: id)!);
      expect(p.main.layers.length, 2);
      run(p, EditorPalette.defaultCommand('split_layer', time: 1, layer: id)!);
      expect(p.main.layers.length, 3);
      run(p, EditorPalette.defaultCommand('set_camera_mode', time: 0)!);
    });

    test('the command reference line of an op is found', () {
      expect(EditorPalette.specFor('reorder_layer'), startsWith('reorder_layer {'));
      expect(EditorPalette.specFor('no_such_op_xyz'), isNull);
    });
  });

  group('widgets', () {
    testWidgets('MButton: primary, ghost and icon kinds tap; a disabled one does not', (tester) async {
      int taps = 0;
      await tester.pumpWidget(host(Column(mainAxisSize: MainAxisSize.min, children: [
        MButton.primary(label: 'Export', icon: Icons.ios_share_rounded, onPressed: () => taps++),
        MButton.ghost(label: 'Cancel', onPressed: () => taps++, selected: true),
        MButton.icon(icon: Icons.add, tooltip: 'Add', shortcut: 'A', onPressed: () => taps++, dense: true),
        const MButton.ghost(label: 'Off'),
      ])));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Export'));
      await tester.tap(find.text('Cancel'));
      await tester.tap(find.byIcon(Icons.add));
      await tester.tap(find.text('Off'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(taps, 3);
    });

    testWidgets('MPanel collapses and expands its body', (tester) async {
      bool? collapsed;
      await tester.pumpWidget(host(SizedBox(
        width: 320,
        child: MPanel(
          title: 'Layers',
          icon: Icons.layers_outlined,
          collapsible: true,
          onCollapsedChanged: (v) => collapsed = v,
          child: const Text('body text'),
        ),
      )));
      expect(find.text('LAYERS'), findsOneWidget);
      expect(find.text('body text'), findsOneWidget);
      await tester.tap(find.text('LAYERS'));
      await tester.pumpAndSettle();
      expect(collapsed, isTrue);
      expect(find.text('body text'), findsNothing);
      await tester.tap(find.text('LAYERS'));
      await tester.pumpAndSettle();
      expect(collapsed, isFalse);
      expect(find.text('body text'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('MPanel with expand fills a bounded parent', (tester) async {
      await tester.pumpWidget(host(const SizedBox(
        width: 320,
        height: 240,
        child: MPanel(title: 'Effects', expand: true, child: Text('fills')),
      )));
      expect(find.text('fills'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('MTabs reports the tapped tab', (tester) async {
      int index = 0;
      await tester.pumpWidget(host(StatefulBuilder(
        builder: (context, set) => MTabs(
          tabs: const ['Edit', 'Camera', 'Effects'],
          icons: const [Icons.tune_rounded, Icons.videocam_outlined, Icons.auto_fix_high_outlined],
          index: index,
          onChanged: (i) => set(() => index = i),
        ),
      )));
      await tester.tap(find.text('Effects'));
      await tester.pumpAndSettle();
      expect(index, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('MSlider shows its label and a formatted value, and clamps', (tester) async {
      await tester.pumpWidget(host(SizedBox(
        width: 300,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          MSlider(label: 'Opacity', value: 250, min: 0, max: 100, onChanged: (_) {}, format: (v) => '${v.round()} %'),
          MSlider(value: 0.5, onChanged: (_) {}),
        ]),
      )));
      expect(find.text('Opacity'), findsOneWidget);
      expect(find.text('100 %'), findsOneWidget);
      expect(find.text('0.5'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('MChip, MKbd and MTooltip build and the chip taps', (tester) async {
      int taps = 0;
      await tester.pumpWidget(host(Row(mainAxisSize: MainAxisSize.min, children: [
        MChip(label: 'Video', color: MLayer.video, onTap: () => taps++),
        const MChip(label: 'Selected', icon: Icons.check_rounded, selected: true),
        const MKbd('Ctrl+K'),
        const MTooltip(message: 'Split', shortcut: 'S', child: Icon(Icons.content_cut)),
      ])));
      await tester.tap(find.text('Video'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(taps, 1);
      expect(find.text('Ctrl+K'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('MEmptyState shows title, message, shortcut and runs its action', (tester) async {
      int taps = 0;
      await tester.pumpWidget(host(MEmptyState(
        icon: Icons.add_photo_alternate_outlined,
        title: 'Nothing here yet',
        message: 'Add photos, videos or text to start.',
        shortcut: 'Ctrl+I',
        actionLabel: 'Import files',
        onAction: () => taps++,
      )));
      expect(find.text('Nothing here yet'), findsOneWidget);
      expect(find.text('Add photos, videos or text to start.'), findsOneWidget);
      expect(find.text('Ctrl+I'), findsOneWidget);
      await tester.tap(find.text('Import files'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('MToast appears, then leaves by itself', (tester) async {
      await tester.pumpWidget(host(Builder(
        builder: (ctx) => TextButton(
          onPressed: () => MToast.show(ctx, 'Saved', kind: MToastKind.success, duration: const Duration(seconds: 2)),
          child: const Text('go'),
        ),
      )));
      await tester.tap(find.text('go'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Saved'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.text('Saved'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('render progress card', () {
    test('time left comes from the frame counter and the stopwatch', () {
      const card = RenderProgressCard(frame: 150, frames: 300, elapsed: Duration(seconds: 30));
      expect(card.fraction, closeTo(0.5, 1e-9));
      expect(card.secondsLeft, closeTo(30, 1e-9));
      expect(card.speed, closeTo(5, 1e-9));
      const early = RenderProgressCard(frame: 1, frames: 300, elapsed: Duration(milliseconds: 200));
      expect(early.secondsLeft, isNull);
      expect(early.speed, isNull);
      const done = RenderProgressCard(frame: 300, frames: 300, elapsed: Duration(seconds: 60), finishing: true);
      expect(done.fraction, 1);
      expect(done.secondsLeft, isNull);
    });

    testWidgets('shows percent, time left, elapsed, speed and a cancel button', (tester) async {
      int cancels = 0;
      await tester.pumpWidget(host(SizedBox(
        width: 600,
        child: RenderProgressCard(
          frame: 150,
          frames: 300,
          elapsed: const Duration(seconds: 30),
          detail: '1920 × 1080 · 30 fps',
          onCancel: () => cancels++,
        ),
      )));
      expect(find.text('Rendering'), findsOneWidget);
      expect(find.text('50 %'), findsOneWidget);
      expect(find.text('30 s'), findsNWidgets(2)); // time left and elapsed
      expect(find.text('5.0 fps'), findsOneWidget);
      expect(find.text('150 / 300'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      expect(cancels, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('finishing state has no cancel button', (tester) async {
      await tester.pumpWidget(host(const SizedBox(
        width: 600,
        child: RenderProgressCard(frame: 300, frames: 300, elapsed: Duration(seconds: 61), finishing: true),
      )));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Mixing audio and saving…'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
      expect(find.text('1 m 01 s'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('shortcut sheet', () {
    testWidgets('lists categories and filters while typing', (tester) async {
      await tester.pumpWidget(host(const ShortcutSheet(legacy: [('M', 'Add a marker at the playhead')])));
      expect(find.text('Keyboard & mouse'), findsOneWidget);
      expect(find.text('PLAYBACK'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'marker');
      await tester.pump();
      expect(find.text('Add a marker at the playhead'), findsOneWidget);
      expect(find.text('PLAYBACK'), findsNothing);
      await tester.enterText(find.byType(TextField), 'qqqqzzzz');
      await tester.pump();
      expect(find.text('No shortcut matches'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('command palette', () {
    testWidgets('typing filters, Enter runs the first hit after the palette closes', (tester) async {
      final ran = <String>[];
      final actions = [
        PaletteAction('Export video', 'Project', Icons.ios_share_rounded, () => ran.add('export'), hint: 'Ctrl+E'),
        PaletteAction('Duplicate layer', 'Edit op', Icons.bolt_rounded, () => ran.add('dup'), keywords: 'duplicate_layer'),
        PaletteAction('Effect: Glow', 'Effect', Icons.auto_fix_high_outlined, () => ran.add('glow')),
      ];
      await tester.pumpWidget(host(Builder(
        builder: (ctx) => TextButton(onPressed: () => CommandPalette.open(ctx, actions), child: const Text('open')),
      )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Export video'), findsOneWidget);
      expect(find.text('3 of 3'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'duplicate_layer');
      await tester.pump();
      expect(find.text('Duplicate layer'), findsOneWidget);
      expect(find.text('Export video'), findsNothing);
      expect(find.text('1 of 3'), findsOneWidget);

      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();
      expect(ran, ['dup']);
      expect(find.text('Duplicate layer'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tapping a row runs it; no hit shows the empty state', (tester) async {
      final ran = <String>[];
      final actions = [
        PaletteAction('Export video', 'Project', Icons.ios_share_rounded, () => ran.add('export')),
        PaletteAction('Effect: Glow', 'Effect', Icons.auto_fix_high_outlined, () => ran.add('glow')),
      ];
      await tester.pumpWidget(host(Builder(
        builder: (ctx) => TextButton(onPressed: () => CommandPalette.open(ctx, actions), child: const Text('open')),
      )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'qqqqzzzz');
      await tester.pump();
      expect(find.text('Nothing matches'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      await tester.tap(find.text('Effect: Glow'));
      await tester.pumpAndSettle();
      expect(ran, ['glow']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the editor palette has every edit op, and an add action edits the project', (tester) async {
      final p = newProject();
      final c = EditorController(p, _MemStorage());
      late BuildContext ctx;
      await tester.pumpWidget(host(Builder(builder: (context) {
        ctx = context;
        return const SizedBox();
      })));
      final actions = EditorPalette.actions(ctx, c, extra: [PaletteAction('Export video', 'Project', Icons.ios_share_rounded, () {})]);
      expect(actions.first.label, 'Export video');
      final opKeys = {for (final a in actions) if (a.group == 'Edit op') a.keywords};
      for (final op in EditCommands.ops) {
        expect(opKeys.contains(op), isTrue, reason: op);
      }
      expect(actions.any((a) => a.group == 'Effect'), isTrue);
      expect(actions.any((a) => a.group == 'Component'), isTrue);
      expect(actions.any((a) => a.group == 'Transition'), isTrue);
      expect(actions.any((a) => a.group == 'Look'), isTrue);

      actions.firstWhere((a) => a.label == 'Add text layer').run();
      expect(p.main.layers.length, 1);
      expect(c.selectedLayerId, p.main.layers.first.id);
      actions.firstWhere((a) => a.group == 'Edit op' && a.keywords == 'duplicate_layer').run();
      expect(p.main.layers.length, 2);
      c.undo();
      expect(p.main.layers.length, 1);

      await tester.pumpWidget(const SizedBox());
      c.dispose();
      expect(tester.takeException(), isNull);
    });
  });

  group('workspace switcher', () {
    testWidgets('shows the current workspace and reports the picked one', (tester) async {
      MWorkspace? picked;
      await tester.pumpWidget(host(WorkspaceSwitcher(current: 'edit', onPick: (w) => picked = w)));
      expect(find.text('Edit'), findsOneWidget);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maps'));
      await tester.pumpAndSettle();
      expect(picked?.id, 'maps');
      expect(tester.takeException(), isNull);
    });
  });

  group('timeline polish', () {
    testWidgets('paints layer bars, type colours and keyframes without exceptions', (tester) async {
      final p = newProject();
      run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'bg', 'color': '#101826', 'start': 0, 'duration': 8});
      run(p, {'op': 'add_layer', 'type': 'text', 'id': 't', 'text': 'TITLE', 'start': 1, 'duration': 4});
      run(p, {'op': 'set_keyframe', 'target': 't', 'prop': 'opacity', 'time': 1, 'value': 0});
      run(p, {'op': 'set_keyframe', 'target': 't', 'prop': 'opacity', 'time': 2, 'value': 100});
      run(p, {'op': 'update_layer', 'layer': 'bg', 'visible': false});
      final c = EditorController(p, _MemStorage());
      await tester.pumpWidget(host(SizedBox(
        width: 760,
        height: 240,
        child: TimelineView(controller: c, onLayerMenu: (_) {}),
      )));
      expect(tester.takeException(), isNull);
      c.select('t');
      await tester.pump();
      expect(tester.takeException(), isNull);
      c.selectCamera();
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
  });
}
