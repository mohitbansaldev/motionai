import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ai/agent.dart';
import '../core/model/layer.dart';
import '../core/model/project.dart';
import '../platform/win_window.dart';
import '../services/media_importer.dart';
import '../services/project_storage.dart';
import '../state/editor_controller.dart';
import 'captions_sheet.dart';
import 'command_console.dart';
import 'export_screen.dart';
import 'common.dart';
import 'panels/add_panel.dart';
import 'panels/ai_panel.dart';
import 'panels/camera_panel.dart';
import 'panels/effects_panel.dart';
import 'panels/layer_panel.dart';
import 'preview/multi_view.dart'; // win-40
import 'preview/fullscreen_preview.dart'; // win-46
import '../platform/flow_panel.dart'; // win-51
import 'timeline/timeline_media.dart'; // win-51
import 'versions_dialog.dart'; // win-51
import 'quick_tools.dart'; // win-60
import '../services/taste_marks.dart'; // win-60
import 'memory_meter.dart'; // win-56
import 'preview/player_bar.dart'; // win-58
import 'preview/preview_quality.dart'; // PERF (Agent O)
import 'timeline/scrub_bar.dart'; // win-58
import '../state/marker_nav.dart'; // win-58
import 'theme.dart';
import 'preview/gizmo3d.dart' show ViewTools; // win-43
import 'audio/auto_sound_dialog.dart'; // win-56
import 'timeline/timeline_view.dart';
import 'library/library_sheet.dart';
import 'library/save_template_dialog.dart';
import 'library/template_gallery.dart';
import 'director_screen.dart';
import 'audio/sound_sheet.dart';
import 'bulk/bulk_actions.dart'; // BULK (Agent N)
import 'bulk/bulk_bar.dart'; // BULK (Agent N)
import 'bulk/bulk_menu.dart'; // BULK (Agent N)
import '../remote/remote_control.dart'; // MCP (Agent P)
// v4-ui >>> command palette, shortcut cheat sheet, workspaces
import 'design/command_palette.dart';
import 'design/shortcuts.dart';
import 'design/workspaces.dart';
// <<< v4-ui

class EditorScreen extends StatefulWidget {
  final Project project;
  final ProjectStorage storage;
  const EditorScreen({super.key, required this.project, required this.storage});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> with TickerProviderStateMixin {
  late final EditorController c = EditorController(widget.project, widget.storage);
  late final TabController _tabs = TabController(length: 5, vsync: this, initialIndex: _desktopOs ? 1 : 0); // win-51: Edit beside the Add drawer
  late final EditAgent _agent = EditAgent(c);
  String? _lastSelection;
  bool _lastCamera = false;
  final _timelineKey = GlobalKey<TimelineViewState>();
  double _timelineH = 320;
  TimelineSize _timelineSize = TimelineSize.normal; // win-52
  bool _leftOpen = true; // win-43: desktop left drawer (Add / media)
  bool _dropHover = false;
  bool _importing = false;
  Timer? _nudgeTimer;

  // v4-ui >>> workspaces (saved panel layouts) + command palette (Ctrl+K)
  String _uiWorkspace = MWorkspaces.edit.id;
  bool _uiRightOpen = true;

  void _uiApplyWorkspace(MWorkspace w, {bool persist = true}) {
    setState(() {
      _uiWorkspace = w.id;
      _leftOpen = w.left;
      _uiRightOpen = w.right;
      _timelineH = w.timeline;
    });
    if (_tabs.index != w.tab) _tabs.animateTo(w.tab);
    if (persist) WorkspaceStore.save(w.id);
  }

  void _uiPalette() {
    PaletteAction tab(int i, String name) => PaletteAction('Open $name panel', 'Panel', Icons.tab_rounded, () => _tabs.animateTo(i), keywords: 'tab dock');
    CommandPalette.open(context, EditorPalette.actions(context, c, extra: [
      PaletteAction('Export video', 'Project', Icons.ios_share_rounded, _export, hint: 'Ctrl+E', keywords: 'render mp4'),
      PaletteAction('Import files', 'Project', Icons.file_download_outlined, _importDialog, hint: 'Ctrl+I', keywords: 'photos videos audio media'),
      PaletteAction('Rename project', 'Project', Icons.edit_outlined, _rename),
      PaletteAction('Keyboard shortcuts', 'Help', Icons.keyboard_alt_outlined, _showShortcuts, hint: 'F1', keywords: 'cheat sheet keys'),
      tab(0, 'Add'),
      tab(1, 'Edit'),
      tab(2, 'Camera'),
      tab(3, 'Effects'),
      tab(4, 'AI'),
      for (final w in MWorkspaces.all)
        PaletteAction('Workspace: ${w.label}', 'Workspace', w.icon, () => _uiApplyWorkspace(w), keywords: 'layout ${w.hint}'),
      PaletteAction('Toggle Add drawer (left)', 'Panel', Icons.view_sidebar_outlined, () => setState(() => _leftOpen = !_leftOpen), keywords: 'show hide'),
      PaletteAction('Toggle panel dock (right)', 'Panel', Icons.view_sidebar_outlined, () => setState(() => _uiRightOpen = !_uiRightOpen), keywords: 'show hide'),
      PaletteAction('Timeline: fit the whole video', 'Timeline', Icons.fit_screen_outlined, () => _timelineKey.currentState?.zoomToFit(), hint: 'Ctrl+0'),
      PaletteAction('Auto sound for this scene', 'Sound', Icons.graphic_eq_rounded, () => AutoSoundDialog.open(context, c), keywords: 'sfx effects'), // win-56
      PaletteAction('Timeline: graph editor', 'Timeline', Icons.show_chart_rounded, () => TimelineOptions.instance.setGraph(!TimelineOptions.instance.graph), hint: 'G', keywords: 'curve ease speed'),
      PaletteAction('Timeline: zoom in', 'Timeline', Icons.zoom_in_rounded, () => _timelineKey.currentState?.zoomBy(1.4), hint: '+'),
      PaletteAction('Timeline: zoom out', 'Timeline', Icons.zoom_out_rounded, () => _timelineKey.currentState?.zoomBy(1 / 1.4), hint: '−'),
    ]));
  }
  // <<< v4-ui

  static bool get _desktopOs => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  @override
  void initState() {
    super.initState();
    c.attachTicker(this);
    c.addListener(_onSelectionChange);
    c.seek(0);
    c.startAutoVersions(); // win-60
    TasteMarks.instance.load(); // win-60
    QuickTools.loadLook(); // win-60
    HardwareKeyboard.instance.addHandler(_onKey);
    WinWindow.setTitle(c.project.name);
    c.storage.setOpen(c.project.id); // win-51: offered again if the app stops unexpectedly
    RemoteControl.instance.attach(c); // MCP (Agent P): Claude can drive this editor
    // v4-ui >>> restore the last workspace
    WorkspaceStore.load().then((id) {
      if (mounted && id != _uiWorkspace) _uiApplyWorkspace(MWorkspaces.byId(id), persist: false);
    });
    // <<< v4-ui
  }

  void _onSelectionChange() {
    if (c.selectedLayerId != _lastSelection && c.selectedLayerId != null && _tabs.index == 0) {
      _tabs.animateTo(1);
    }
    if (c.cameraSelected && !_lastCamera) _tabs.animateTo(2);
    _lastSelection = c.selectedLayerId;
    _lastCamera = c.cameraSelected;
  }

  @override
  void dispose() {
    RemoteControl.instance.detach(c); // MCP (Agent P)
    HardwareKeyboard.instance.removeHandler(_onKey);
    _nudgeTimer?.cancel();
    if (_nudgeTimer != null) c.endGesture();
    WinWindow.setTitle(null);
    c.removeListener(_onSelectionChange);
    c.pause();
    c.storage.setOpen(null); // win-51
    c.dispose();
    _tabs.dispose();
    super.dispose();
  }

  void _layerMenu(Layer l) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(children: [
          ListTile(title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.bold))),
          ListTile(
            leading: const Icon(Icons.arrow_upward),
            title: const Text('Move layer up'),
            onTap: () {
              Navigator.pop(ctx);
              c.tryRun({'op': 'reorder_layer', 'layer': l.id, 'index': (c.comp.indexOf(l.id) - 1).clamp(0, 9999)});
            },
          ),
          ListTile(
            leading: const Icon(Icons.arrow_downward),
            title: const Text('Move layer down'),
            onTap: () {
              Navigator.pop(ctx);
              c.tryRun({'op': 'reorder_layer', 'layer': l.id, 'index': c.comp.indexOf(l.id) + 1});
            },
          ),
          ListTile(
            leading: const Icon(Icons.content_cut),
            title: const Text('Split at playhead'),
            onTap: () {
              Navigator.pop(ctx);
              final e = c.tryRun({'op': 'split_layer', 'layer': l.id, 'time': c.time});
              if (e != null) showSnack(context, e);
            },
          ),
          ListTile(
            leading: const Icon(Icons.copy),
            title: const Text('Duplicate'),
            onTap: () {
              Navigator.pop(ctx);
              c.tryRun({'op': 'duplicate_layer', 'layer': l.id});
            },
          ),
          ListTile(
            leading: Icon(l.locked ? Icons.lock_open : Icons.lock_outline),
            title: Text(l.locked ? 'Unlock' : 'Lock'),
            onTap: () {
              Navigator.pop(ctx);
              c.tryRun({'op': 'update_layer', 'layer': l.id, 'locked': !l.locked});
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
            title: const Text('Delete'),
            onTap: () {
              Navigator.pop(ctx);
              c.tryRun({'op': 'remove_layer', 'layer': l.id});
            },
          ),
        ]),
      ),
    );
  }


  // ------------------------------------------------------------ desktop

  /// Right-click menu for a layer (timeline clip or the selected layer in
  /// the preview). Same actions as the phone's long-press sheet.
  Future<void> _layerContextMenu(Layer l, Offset global) async {
    // BULK (Agent N): several layers selected → the multi-layer menu.
    if (c.hasMultiSelection && c.isSelected(l.id)) return BulkMenu.show(context, c, global);
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final pos = RelativeRect.fromRect(global & const Size(1, 1), Offset.zero & overlay.size);
    PopupMenuItem<String> item(String v, IconData icon, String label, [String? keys, Color? color]) => PopupMenuItem(
          value: v,
          height: 36,
          child: Row(children: [
            Icon(icon, size: 18, color: color ?? MA.textDim),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: TextStyle(fontSize: 13, color: color))),
            if (keys != null) Text(keys, style: const TextStyle(fontSize: 11.5, color: MA.textDim)),
          ]),
        );
    final v = await showMenu<String>(
      context: context,
      position: pos,
      color: MA.surface2,
      items: [
        PopupMenuItem(enabled: false, height: 30, child: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
        item('split', Icons.content_cut, 'Split at playhead', 'S'),
        item('dup', Icons.copy, 'Duplicate', 'Ctrl+D'),
        item('up', Icons.arrow_upward, 'Bring forward'),
        item('down', Icons.arrow_downward, 'Send backward'),
        item('vis', l.visible ? Icons.visibility_off_outlined : Icons.visibility_outlined, l.visible ? 'Hide' : 'Show'),
        item('lock', l.locked ? Icons.lock_open : Icons.lock_outline, l.locked ? 'Unlock' : 'Lock'),
        item('rename', Icons.edit_outlined, 'Rename layer'),
        item('template', Icons.bookmark_add_outlined, 'Save as template…'),
        const PopupMenuDivider(), // win-60
        for (final (id, icon, label) in QuickTools.menuFor(c, l)) item(id, icon, label),
        const PopupMenuDivider(),
        item('delete', Icons.delete_outline, 'Delete', 'Del', Colors.redAccent),
      ],
    );
    if (v == null || !mounted) return;
    if (v.startsWith('q_')) return QuickTools.run(context, c, l, v); // win-60
    String? err;
    switch (v) {
      case 'split':
        err = c.tryRun({'op': 'split_layer', 'layer': l.id, 'time': c.time});
      case 'dup':
        err = c.tryRun({'op': 'duplicate_layer', 'layer': l.id});
      case 'up':
        err = c.tryRun({'op': 'reorder_layer', 'layer': l.id, 'index': (c.comp.indexOf(l.id) - 1).clamp(0, 9999)});
      case 'down':
        err = c.tryRun({'op': 'reorder_layer', 'layer': l.id, 'index': c.comp.indexOf(l.id) + 1});
      case 'vis':
        err = c.tryRun({'op': 'update_layer', 'layer': l.id, 'visible': !l.visible});
      case 'lock':
        err = c.tryRun({'op': 'update_layer', 'layer': l.id, 'locked': !l.locked});
      case 'rename':
        final ctl = TextEditingController(text: l.name);
        final name = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Layer name'),
            content: TextField(controller: ctl, autofocus: true, onSubmitted: (s) => Navigator.pop(ctx, s)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: const Text('Save')),
            ],
          ),
        );
        if (name != null && name.trim().isNotEmpty) err = c.tryRun({'op': 'update_layer', 'layer': l.id, 'name': name.trim()});
      case 'template':
        await SaveTemplateDialog.open(context, c, layers: {l.id});
      case 'delete':
        err = c.tryRun({'op': 'remove_layer', 'layer': l.id});
    }
    if (err != null && mounted) showSnack(context, err);
  }

  bool _typing() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText || ctx.findAncestorStateOfType<EditableTextState>() != null;
  }

  /// Keyboard shortcuts (desktop and phones with a keyboard).
  bool _onKey(KeyEvent e) {
    if (e is KeyUpEvent || !mounted) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? false) || _typing()) return false;
    final kb = HardwareKeyboard.instance;
    final ctrl = kb.isControlPressed || kb.isMetaPressed;
    final shift = kb.isShiftPressed;
    final k = e.logicalKey;
    final repeat = e is KeyRepeatEvent;
    final sel = c.selectedLayer;

    if (ctrl) {
      if (repeat && k != LogicalKeyboardKey.keyZ && k != LogicalKeyboardKey.keyY) return false;
      // PERF (Agent O) >>> Ctrl+Shift+F: preview FPS meter
      if (shift && k == LogicalKeyboardKey.keyF) {
        PreviewQuality.instance.toggleFps();
        return true;
      }
      // <<< PERF (Agent O)
      // v4-ui >>> Ctrl+K: command palette
      if (k == LogicalKeyboardKey.keyK && !shift) {
        _uiPalette();
        return true;
      }
      // <<< v4-ui
      if (_bulkCtrlKey(k, shift)) return true; // BULK (Agent N): Ctrl+A/C/X/V/G, Ctrl+Shift+C, Ctrl+D on a multi-selection
      if (k == LogicalKeyboardKey.keyZ) {
        if (shift) {
          c.redo();
        } else {
          c.undo();
        }
      } else if (k == LogicalKeyboardKey.keyY) {
        c.redo();
      } else if (k == LogicalKeyboardKey.keyD) {
        if (sel != null) c.tryRun({'op': 'duplicate_layer', 'layer': sel.id});
      } else if (k == LogicalKeyboardKey.keyS) {
        c.save().then((_) {
          if (mounted) showSnack(context, 'Saved');
        });
      } else if (k == LogicalKeyboardKey.keyE) {
        _export();
      } else if (k == LogicalKeyboardKey.keyI) {
        _importDialog();
      } else if (k == LogicalKeyboardKey.digit0 || k == LogicalKeyboardKey.numpad0) {
        _timelineKey.currentState?.zoomToFit();
      } else {
        return false;
      }
      return true;
    }

    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight ||
        k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      final step = shift ? 10.0 : 1.0;
      final dx = k == LogicalKeyboardKey.arrowLeft ? -step : (k == LogicalKeyboardKey.arrowRight ? step : 0.0);
      final dy = k == LogicalKeyboardKey.arrowUp ? -step : (k == LogicalKeyboardKey.arrowDown ? step : 0.0);
      if (c.hasMultiSelection && !c.playing) {
        _bulkNudge(dx, dy); // BULK (Agent N): nudge every selected layer
      } else if (sel != null && !sel.locked && !c.playing) {
        _nudge(sel, dx, dy);
      } else if (dx != 0) {
        c.seek(c.time + (shift ? dx.sign : dx.sign * c.comp.frameDuration));
      } else {
        return false;
      }
      return true;
    }
    if (repeat) {
      if (k == LogicalKeyboardKey.comma) c.stepFrames(-1);
      if (k == LogicalKeyboardKey.period) c.stepFrames(1);
      return k == LogicalKeyboardKey.comma || k == LogicalKeyboardKey.period;
    }
    if (_bulkKey(e, shift)) return true; // BULK (Agent N): Shift+3, S, Delete, Esc on a multi-selection
    if (k == LogicalKeyboardKey.space) {
      c.togglePlay();
    } else if (k == LogicalKeyboardKey.keyF && !shift) { // win-46
      FullscreenPreview.open(context, c);
    } else if (k == LogicalKeyboardKey.keyU && c.inPrecomp) { // win-46: up one comp
      c.closeComp();
    } else if (k == LogicalKeyboardKey.keyK) {
      c.pause();
    } else if (k == LogicalKeyboardKey.keyG) { // win-56
      TimelineOptions.instance.setGraph(!TimelineOptions.instance.graph);
    } else if (k == LogicalKeyboardKey.keyJ && shift) { // win-51
      c.playJoin();
    } else if (k == LogicalKeyboardKey.keyJ) {
      c.shuttle(-1);
    } else if (k == LogicalKeyboardKey.keyL) {
      c.shuttle(1);
    } else if (k == LogicalKeyboardKey.keyS) {
      if (sel == null) {
        showSnack(context, 'Select a layer to split');
      } else {
        final err = c.tryRun({'op': 'split_layer', 'layer': sel.id, 'time': c.time});
        if (err != null) showSnack(context, err);
      }
    } else if (k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) {
      if (sel == null) return false;
      c.tryRun({'op': 'remove_layer', 'layer': sel.id});
    } else if (k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.add || k == LogicalKeyboardKey.numpadAdd) {
      _timelineKey.currentState?.zoomBy(1.4);
    } else if (k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract) {
      _timelineKey.currentState?.zoomBy(1 / 1.4);
    } else if (k == LogicalKeyboardKey.backslash) {
      _timelineKey.currentState?.zoomToFit();
    } else if (k == LogicalKeyboardKey.pageDown || k == LogicalKeyboardKey.pageUp) { // win-58
      _toMarker(k == LogicalKeyboardKey.pageDown ? 1 : -1);
    } else if (k == LogicalKeyboardKey.home) {
      c.seek(0);
    } else if (k == LogicalKeyboardKey.end) {
      c.seek(c.comp.duration);
    } else if (k == LogicalKeyboardKey.comma) {
      c.stepFrames(-1);
    } else if (k == LogicalKeyboardKey.period) {
      c.stepFrames(1);
    } else if (k == LogicalKeyboardKey.escape) {
      if (sel == null && !c.cameraSelected && !c.multiSelectMode) {
        if (c.inPrecomp) { c.closeComp(); return true; } // win-46: Esc = back to the parent comp
        return false;
      }
      c.clearSelection(); // BULK (Agent N): clears the whole selection
    } else if (k == LogicalKeyboardKey.keyW) { // win-43 >>> viewer tools
      ViewTools.instance.tool = 'move';
    } else if (k == LogicalKeyboardKey.keyE) {
      ViewTools.instance.tool = 'rotate';
    } else if (k == LogicalKeyboardKey.keyR) {
      ViewTools.instance.tool = 'scale';
    } else if (k == LogicalKeyboardKey.keyC) {
      ViewTools.instance.cycleCamera();
    } else if (k == LogicalKeyboardKey.keyX) {
      ViewTools.instance.local = !ViewTools.instance.local; // <<< win-43
    } else if (k == LogicalKeyboardKey.f1 || k == LogicalKeyboardKey.slash) {
      _showShortcuts();
    } else {
      return false;
    }
    return true;
  }

  static const double _scrubH = 34; // win-58

  /// win-58: Page Up / Page Down.
  void _toMarker(int dir) {
    if (c.jumpMarker(dir)) {
      _timelineKey.currentState?.reveal(c.time);
    } else {
      showSnack(context, c.compMarkers.isEmpty ? 'No markers yet' : (dir > 0 ? 'This is the last marker' : 'This is the first marker'));
    }
  }

  // BULK (Agent N) >>> multi-selection shortcuts
  bool _bulkCtrlKey(LogicalKeyboardKey k, bool shift) {
    if (k == LogicalKeyboardKey.keyA) {
      c.selectAll();
      return true;
    }
    if (k == LogicalKeyboardKey.keyC && shift) {
      if (c.selectionCount == 0) return false;
      BulkMenu.run(context, c, 'precomp');
      return true;
    }
    if (k == LogicalKeyboardKey.keyC) {
      if (c.selectionCount == 0) return false;
      BulkMenu.run(context, c, 'copy');
      return true;
    }
    if (k == LogicalKeyboardKey.keyX) {
      if (c.selectionCount == 0) return false;
      BulkMenu.run(context, c, 'cut');
      return true;
    }
    if (k == LogicalKeyboardKey.keyV) {
      BulkActions(c).pasteLayers(atOriginalTime: shift).then((err) {
        if (mounted) bulkReport(context, err);
      });
      return true;
    }
    if (k == LogicalKeyboardKey.keyG) {
      if (c.selectionCount == 0) return false;
      BulkMenu.run(context, c, 'group');
      return true;
    }
    if (k == LogicalKeyboardKey.keyD && c.hasMultiSelection) {
      BulkMenu.run(context, c, 'dup');
      return true;
    }
    return false;
  }

  bool _bulkKey(KeyEvent e, bool shift) {
    final k = e.logicalKey;
    final kb = HardwareKeyboard.instance;
    if (kb.isAltPressed) return false;
    if (shift && (e.physicalKey == PhysicalKeyboardKey.digit3 || k == LogicalKeyboardKey.digit3 || k == LogicalKeyboardKey.numberSign)) {
      if (c.selectionCount == 0) return false;
      bulkReport(context, BulkActions(c).toggle3D());
      return true;
    }
    if (!c.hasMultiSelection) return false;
    if (k == LogicalKeyboardKey.keyS) {
      BulkMenu.run(context, c, 'split');
      return true;
    }
    if (k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) {
      BulkMenu.run(context, c, 'delete');
      return true;
    }
    return false;
  }

  /// Nudges every selected layer; key-repeats merge into one undo step.
  void _bulkNudge(double dx, double dy) {
    if (_nudgeTimer == null) c.beginGesture();
    _nudgeTimer?.cancel();
    BulkActions(c).nudge(dx, dy, record: false);
    _nudgeTimer = Timer(const Duration(milliseconds: 600), () {
      _nudgeTimer = null;
      c.endGesture();
    });
  }
  // <<< BULK (Agent N)

  /// Moves the selected layer by (dx, dy) comp pixels; key-repeats merge
  /// into one undo step.
  void _nudge(Layer l, double dx, double dy) {
    if (_nudgeTimer == null) c.beginGesture();
    _nudgeTimer?.cancel();
    final p = l.prop(Props.position).valueAt(c.time);
    c.tryRun({
      'op': 'set_property',
      'layer': l.id,
      'prop': Props.position,
      'value': [p[0] + dx, p[1] + dy, if (p.length > 2) p[2]],
    }, record: false);
    _nudgeTimer = Timer(const Duration(milliseconds: 600), () {
      _nudgeTimer = null;
      c.endGesture();
    });
  }

  void _showShortcuts() {
    const rows = [
      ('Space', 'Play / pause'),
      ('J  K  L', 'Shuttle back / stop / forward (press again = faster)'),
      ('← →', 'Previous / next frame (Shift = 1 s); with a layer selected: nudge'),
      ('↑ ↓ ← →', 'Nudge selected layer 1 px (Shift = 10 px)'),
      (',  .', 'Previous / next frame'),
      ('Home / End', 'Go to start / end'),
      ('S', 'Split selected layer at the playhead'),
      ('G', 'Graph editor in the timeline'), // win-56
      ('W / E / R', 'Viewer: move / rotate / scale gizmo'), // win-43
      ('C', 'Viewer: camera tools (orbit → pan → dolly)'),
      ('X', 'Gizmo axes: world / local'),
      ('Ctrl+D', 'Duplicate layer'),
      ('Delete', 'Delete layer'),
      ('Ctrl+Z / Ctrl+Y', 'Undo / redo'),
      ('+ / −', 'Timeline zoom in / out'),
      ('\\ or Ctrl+0', 'Fit the whole video in the timeline'),
      ('Ctrl + wheel', 'Zoom the timeline at the mouse'),
      ('Shift + wheel', 'Scroll the timeline sideways'),
      ('Right-click', 'Layer menu'),
      ('Ctrl+I', 'Import photos, videos or audio'),
      ('Ctrl+S / Ctrl+E', 'Save / export'),
      ('Esc', 'Deselect'),
      // BULK (Agent N): multi-selection
      ('Ctrl/Cmd + click', 'Add / remove a layer from the selection (timeline and preview)'),
      ('Shift + click', 'Select a range of layers (timeline); add to the selection (preview)'),
      ('Drag on empty area', 'Rubber-band select (timeline and preview; Ctrl/Shift adds)'),
      ('Ctrl+A', 'Select all layers of the open comp'),
      ('Ctrl+C / X / V', 'Copy / cut / paste layers (paste at the playhead; works across comps and projects)'),
      ('Ctrl+Shift+V', 'Paste layers at their original time'),
      ('Ctrl+G', 'Group the selection into a null parent'),
      ('Ctrl+Shift+C', 'Precompose the selection'),
      ('Shift+3', 'Make the selection 3D / 2D'),
      ('Drag a selected clip', 'Moves every selected clip in time (Alt+drag duplicates)'),
      ('Drag in the preview', 'Moves every selected layer (pinch: scale/rotate around the selection centre)'),
      ('Alt + wheel', 'Scale the selection in the preview (Alt+Shift+wheel rotates)'),
      ('Right-click', 'With several layers selected: the multi-layer menu'),
    ];
    // v4-ui >>> searchable cheat sheet from the central map (lib/ui/design/shortcuts.dart);
    // rows above that the map does not know yet still show there, under "More".
    if (mounted) {
      ShortcutSheet.show(context, legacy: rows);
      return;
    }
    // <<< v4-ui
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keyboard & mouse'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final (k, d) in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 130, child: Text(k, style: const TextStyle(fontWeight: FontWeight.w700, color: MA.accent2))),
                    Expanded(child: Text(d, style: const TextStyle(color: MA.textDim))),
                  ]),
                ),
            ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
      ),
    );
  }

  Future<void> _importDialog() async {
    final kind = await showDialog<MediaType>(
      context: context,
      builder: (ctx) => SimpleDialog(title: const Text('Import'), children: [
        SimpleDialogOption(onPressed: () => Navigator.pop(ctx, MediaType.video), child: const Text('Videos')),
        SimpleDialogOption(onPressed: () => Navigator.pop(ctx, MediaType.image), child: const Text('Photos')),
        SimpleDialogOption(onPressed: () => Navigator.pop(ctx, MediaType.audio), child: const Text('Music / voice-over')),
      ]),
    );
    if (kind == null) return;
    final importer = MediaImporter(c.storage);
    final picked = await importer.pick(kind: kind);
    await _addAssets(picked, importer.errors);
  }

  /// Files dropped from Explorer: import and place them at the playhead.
  Future<void> _onDrop(DropDoneDetails d) async {
    setState(() => _dropHover = false);
    final paths = [for (final f in d.files) if (f.path.isNotEmpty) f.path];
    if (paths.isEmpty) return;
    setState(() => _importing = true);
    try {
      final importer = MediaImporter(c.storage);
      final assets = await importer.importPaths(paths);
      await _addAssets(assets, importer.errors);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _addAssets(List<MediaAsset> assets, List<String> errors) async {
    if (!mounted) return;
    if (errors.isNotEmpty) showSnack(context, 'Could not import ${errors.join('; ')}');
    if (assets.isEmpty) return;
    for (final a in assets) {
      c.project.media[a.id] = a;
    }
    c.mediaChanged();
    var t = c.time;
    final cmds = <Map<String, dynamic>>[];
    for (final a in assets) {
      cmds.add({
        'op': 'add_layer',
        'type': a.type.name,
        'media': a.id,
        'start': t,
        if (a.type == MediaType.audio) 'index': c.comp.layers.length + cmds.length,
      });
      t += a.type == MediaType.image ? 5 : a.duration;
    }
    final err = c.tryRun({'op': 'batch', 'commands': cmds});
    if (!mounted) return;
    if (err != null) {
      showSnack(context, err);
    } else {
      c.select(c.comp.layers.first.id);
      showSnack(context, 'Added ${assets.length} file${assets.length == 1 ? '' : 's'}');
    }
  }

  Future<void> _rename() async {
    final ctl = TextEditingController(text: c.project.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Project name'),
        content: TextField(controller: ctl, autofocus: true, onSubmitted: (s) => Navigator.pop(ctx, s)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: const Text('Save')),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      setState(() => c.project.name = name.trim());
      WinWindow.setTitle(c.project.name);
      c.save();
    }
  }

  Future<void> _export() async {
    c.pause();
    await c.save();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExportScreen(project: c.project)));
  }

  // win-43 >>> top bar: brand mark, project + format pill, Claude link status, undo/redo, menu, Export
  PreferredSizeWidget _appBar() => AppBar(
        titleSpacing: 0,
        toolbarHeight: 52,
        shape: const Border(bottom: BorderSide(color: MA.stroke)),
        leading: IconButton(tooltip: 'Projects', icon: const Icon(Icons.arrow_back_ios_new, size: 17), onPressed: () => Navigator.pop(context)),
        title: Row(children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(gradient: MA.gradient, borderRadius: BorderRadius.circular(7)),
            child: const Icon(Icons.movie_filter_rounded, size: 16, color: MA.onAccent),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _rename,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(c.project.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _pill('${c.comp.width.round()}×${c.comp.height.round()} · ${c.comp.fps.round()} fps'),
        ]),
        actions: [
          if (RemoteControl.supported)
            ListenableBuilder(
              listenable: RemoteControl.instance,
              builder: (_, _) {
                final rc = RemoteControl.instance;
                final live = rc.connected;
                return Tooltip(
                  message: live ? 'Claude is connected${rc.client == null ? '' : ' (${rc.client})'}' : (rc.running ? 'Claude control is on — waiting for Claude' : 'Claude control is off'),
                  child: Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(color: MA.surface2, borderRadius: BorderRadius.circular(20), border: Border.all(color: MA.stroke)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: live ? MA.success : (rc.running ? MA.warning : MA.textFaint))),
                      const SizedBox(width: 6),
                      Text(live ? 'Claude live' : 'Claude', style: const TextStyle(fontSize: 11.5, color: MA.textDim, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                );
              },
            ),
          // v4-ui >>> workspace switcher + command palette button
          if (_desktopOs) WorkspaceSwitcher(current: _uiWorkspace, onPick: _uiApplyWorkspace),
          if (_desktopOs) IconButton(tooltip: 'Command palette (Ctrl+K)', icon: const Icon(Icons.search_rounded, size: 19), onPressed: _uiPalette),
          // <<< v4-ui
          AnimatedBuilder(
            animation: c,
            builder: (_, _) => Row(children: [
              IconButton(tooltip: 'Undo (Ctrl+Z)', icon: const Icon(Icons.undo_rounded, size: 19), onPressed: c.canUndo ? c.undo : null),
              IconButton(tooltip: 'Redo (Ctrl+Y)', icon: const Icon(Icons.redo_rounded, size: 19), onPressed: c.canRedo ? c.redo : null),
            ]),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: _menu,
            itemBuilder: (_) => [
              if (_desktopOs) const PopupMenuItem(value: 'import', child: Text('Import files…  (Ctrl+I)')),
              const PopupMenuItem(value: 'director', child: Text('Director (AI makes the video)')),
              const PopupMenuItem(value: 'templates', child: Text('Templates')),
              const PopupMenuItem(value: 'library', child: Text('Asset library')),
              const PopupMenuItem(value: 'sound', child: Text('Sound FX, beats & mix')),
              const PopupMenuItem(value: 'voice', child: Text('Markers from the voice-over')), // win-51
              const PopupMenuItem(value: 'join', child: Text('Check the nearest join  (Shift+J)')), // win-51
              const PopupMenuItem(value: 'versions', child: Text('Versions…')), // win-51
              // win-60
              const PopupMenuItem(value: 'preview8', child: Text('Short preview video (8 s from here)')),
              const PopupMenuItem(value: 'look', child: Text('My look on this scene')),
              const PopupMenuItem(value: 'savelook', child: Text('Save the selection as my look')),
              const PopupMenuItem(value: 'credits', child: Text('Sources and credits…')),
              const PopupMenuItem(value: 'rename', child: Text('Rename project')),
              const PopupMenuItem(value: 'captions', child: Text('Auto captions')),
              const PopupMenuItem(value: 'console', child: Text('Edit commands (developer)')),
              if (_desktopOs) const PopupMenuItem(value: 'keys', child: Text('Keyboard shortcuts  (F1)')),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 6),
            child: GradientButton(label: 'Export', icon: Icons.ios_share_rounded, onTap: _export),
          ),
        ],
      );

  /// win-51: a marker at the start of every spoken line.
  Future<void> _markVoice() async {
    try {
      final n = (await c.markVoice()).length;
      if (mounted) showSnack(context, '$n lines marked');
    } catch (e) {
      if (mounted) showSnack(context, '$e'.replaceFirst('Bad state: ', ''));
    }
  }

  void _menu(String v) {
    if (v == 'console') CommandConsole.open(context, c);
    if (v == 'captions') CaptionsSheet.open(context, c);
    if (v == 'join') c.playJoin(); // win-51
    if (v == 'voice') _markVoice(); // win-51
    if (v == 'versions') VersionsDialog.open(context, c); // win-51
    if (v == 'rename') _rename();
    if (v == 'preview8') QuickTools.preview(context, c); // win-60
    if (v == 'look') QuickTools.lookOnScene(context, c);
    if (v == 'savelook') QuickTools.saveLook(context, c);
    if (v == 'credits') QuickTools.credits(context, c);
    if (v == 'keys') _showShortcuts();
    if (v == 'import') _importDialog();
    if (v == 'library') LibrarySheet.open(context, c);
    if (v == 'templates') TemplateGallery.open(context, c);
    if (v == 'director') DirectorScreen.open(context, c);
    if (v == 'sound') SoundSheet.open(context, c);
  }

  Widget _pill(String s) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: MA.surface2, borderRadius: BorderRadius.circular(6), border: Border.all(color: MA.stroke)),
        child: Text(s, style: const TextStyle(fontSize: 11, color: MA.textDim, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
      );

  /// Desktop tool rail (left edge).
  Widget _rail() {
    Widget item(IconData icon, String tip, VoidCallback onTap, {bool on = false, Color? color}) => Tooltip(
          message: tip,
          preferBelow: false,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Container(
              width: 40,
              height: 40,
              margin: const EdgeInsets.symmetric(vertical: 3),
              decoration: BoxDecoration(
                color: on ? MA.accent.withValues(alpha: 0.16) : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: on ? MA.accent.withValues(alpha: 0.5) : Colors.transparent),
              ),
              child: Icon(icon, size: 20, color: on ? MA.accentHi : (color ?? MA.textDim)),
            ),
          ),
        );
    return Container(
      width: 54,
      decoration: const BoxDecoration(color: MA.surface, border: Border(right: BorderSide(color: MA.stroke))),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(children: [
        item(Icons.add_box_outlined, 'Add media, text, shapes', () => setState(() => _leftOpen = !_leftOpen), on: _leftOpen),
        item(Icons.photo_library_outlined, 'Asset library', () => LibrarySheet.open(context, c)),
        item(Icons.dashboard_customize_outlined, 'Templates', () => TemplateGallery.open(context, c)),
        item(Icons.movie_creation_outlined, 'Director (AI makes the video)', () => DirectorScreen.open(context, c)),
        if (FlowPanel.supported) item(Icons.auto_awesome_outlined, 'Google Flow (floating window)', () => FlowPanel.instance.toggle(Navigator.of(context, rootNavigator: true))), // win-51
        item(Icons.graphic_eq_rounded, 'Sound FX, beats & mix', () => SoundSheet.open(context, c)),
        item(Icons.closed_caption_outlined, 'Auto captions', () => CaptionsSheet.open(context, c)),
        item(Icons.slow_motion_video_rounded, 'Short preview video: 8 seconds from here', () => QuickTools.preview(context, c)), // win-60
        item(Icons.history_rounded, 'Versions (go back to an older state)', () => VersionsDialog.open(context, c)), // win-51
        const Spacer(),
        item(Icons.keyboard_alt_outlined, 'Keyboard shortcuts (F1)', _showShortcuts),
        item(Icons.terminal_rounded, 'Edit commands', () => CommandConsole.open(context, c)),
      ]),
    );
  }

  /// Desktop status bar (bottom edge).
  Widget _statusBar() => AnimatedBuilder(
        animation: Listenable.merge([c, c.timeNotifier]),
        builder: (_, _) {
          final t = c.time;
          final fps = c.comp.fps <= 0 ? 30.0 : c.comp.fps;
          final frames = (t * fps).round();
          String tc(double secs) {
            final f = (secs * fps).round();
            final s = f ~/ fps.round();
            return '${(s ~/ 3600).toString().padLeft(2, '0')}:${(s ~/ 60 % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}:${(f % fps.round()).toString().padLeft(2, '0')}';
          }

          final sel = c.selectedLayer;
          const st = TextStyle(fontSize: 11, color: MA.textDim, fontFeatures: [FontFeature.tabularFigures()]);
          return Container(
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: const BoxDecoration(color: MA.surface, border: Border(top: BorderSide(color: MA.stroke))),
            child: Row(children: [
              Text(tc(t), style: st.copyWith(color: MA.accentHi, fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              Text('/ ${tc(c.comp.duration)}', style: st),
              const SizedBox(width: 14),
              Text('frame $frames', style: st),
              const SizedBox(width: 14),
              Text('${c.comp.layers.length} layers', style: st),
              if (sel != null) ...[
                const SizedBox(width: 14),
                Flexible(child: Text('● ${sel.name}', overflow: TextOverflow.ellipsis, style: st.copyWith(color: MA.text))),
              ],
              if (c.cameraSelected) ...[const SizedBox(width: 14), Text('● Camera', style: st.copyWith(color: MA.text))],
              const Spacer(),
              const ExportChip(), // win-56
              MemoryMeter(c: c), // win-56
              const SizedBox(width: 14),
              Text('Camera: ${c.comp.camera.mode.name == 'threeD' ? '3D' : c.comp.camera.mode.name == 'twoD' ? '2D' : 'off'}', style: st),
              const SizedBox(width: 14),
              ListenableBuilder(
                listenable: ViewTools.instance,
                builder: (_, _) => Text('Tool: ${ViewTools.labels[ViewTools.instance.tool] ?? ViewTools.instance.tool}', style: st),
              ),
            ]),
          );
        },
      );
  // <<< win-43

  Widget _preview() => Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF040506), // win-43
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: MA.stroke),
            ),
            child: Stack(fit: StackFit.expand, children: [
              Positioned.fill(
                child: GestureDetector(
                  onSecondaryTapUp: (d) {
                    final l = c.selectedLayer;
                    if (l != null) _layerContextMenu(l, d.globalPosition); // BULK (Agent N): multi menu inside
                  },
                  child: HoverPlayerBar(c: c, child: CompositionViews(controller: c)), // win-40: 1 / 2 / 4 / 1+3 view layouts; win-58
                ),
              ),
              // win-46: full screen + always-visible "back to parent comp"
              Positioned(
                right: 8,
                top: 44, // win-51: under the view switch, not on top of it
                child: AnimatedBuilder(
                  animation: c,
                  builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                    if (c.inPrecomp)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                          icon: const Icon(Icons.arrow_back, size: 16),
                          label: Text(c.compTrail.length > 2 ? 'Back' : 'Back to Main'),
                          onPressed: c.closeComp,
                        ),
                      ),
                    IconButton.filledTonal(
                      tooltip: 'Full screen (F)',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.fullscreen, size: 18),
                      onPressed: () => FullscreenPreview.open(context, c),
                    ),
                  ]),
                ),
              ),
              AnimatedBuilder(
                animation: c,
                builder: (_, _) => c.comp.layers.isEmpty
                    ? Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: MA.card(color: MA.surface.withValues(alpha: 0.9)),
                          child: const Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.add_photo_alternate_outlined, color: MA.accent),
                            SizedBox(width: 10),
                            Text('Add photos, videos or text from the Add tab\nor ask the AI to build a scene',
                                style: TextStyle(fontSize: 12.5, color: MA.textDim)),
                          ]),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ]),
          ),
        ),
      );

  Widget _dock() => Container(
        margin: const EdgeInsets.fromLTRB(10, 8, 10, 0),
        padding: const EdgeInsets.all(4),
        decoration: MA.panel(radius: 12), // win-43
        child: TabBar(
          controller: _tabs,
          dividerColor: Colors.transparent,
          indicatorSize: TabBarIndicatorSize.tab,
          indicator: BoxDecoration(
            color: MA.surface3,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: MA.accent.withValues(alpha: 0.45)),
          ), // win-43
          labelColor: MA.text,
          unselectedLabelColor: MA.textDim,
          labelPadding: EdgeInsets.zero,
          labelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          unselectedLabelStyle: const TextStyle(fontSize: 11),
          onTap: (_) => HapticFeedback.selectionClick(),
          tabs: const [
            Tab(height: 48, icon: Icon(Icons.add_circle_outline, size: 20), text: 'Add'),
            Tab(height: 48, icon: Icon(Icons.tune_rounded, size: 20), text: 'Edit'),
            Tab(height: 48, icon: Icon(Icons.videocam_outlined, size: 20), text: 'Camera'),
            Tab(height: 48, icon: Icon(Icons.auto_fix_high_outlined, size: 20), text: 'Effects'),
            Tab(height: 48, icon: Icon(Icons.auto_awesome, size: 20, color: MA.gold), text: 'AI'),
          ],
        ),
      );

  Widget _panels() => Container(
        margin: const EdgeInsets.fromLTRB(10, 6, 10, 8),
        decoration: MA.panel(radius: 12), // win-43
        clipBehavior: Clip.antiAlias,
        child: TabBarView(
          controller: _tabs,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            AddPanel(c: c),
            LayerPanel(c: c),
            CameraPanel(c: c),
            EffectsPanel(c: c),
            AiPanel(c: c, agent: _agent, onCaptions: () => CaptionsSheet.open(context, c)),
          ],
        ),
      );

  Widget _timeline(double height) => Container(
        height: height,
        margin: const EdgeInsets.symmetric(horizontal: 10),
        decoration: MA.panel(radius: 12), // win-43
        clipBehavior: Clip.antiAlias,
        child: TimelineView(key: _timelineKey, controller: c, onLayerMenu: _layerMenu, onLayerContextMenu: _layerContextMenu),
      );

  /// PC layout: big preview in the middle, panels on the right, a
  /// full-width resizable timeline at the bottom.
  Widget _desktop(BoxConstraints box) {
    final side = (box.maxWidth * 0.27).clamp(330.0, 440.0).toDouble();
    final maxTl = math.max(160.0, box.maxHeight - 332 - _scrubH - 4);
    final tl = switch (_timelineSize) {
      TimelineSize.small => 84.0,
      TimelineSize.big => maxTl,
      TimelineSize.normal => _timelineH.clamp(150.0, maxTl).toDouble(),
    };
    final left = (box.maxWidth * 0.2).clamp(260.0, 340.0).toDouble(); // win-43
    final showLeft = _leftOpen && box.maxWidth >= 1250;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _rail(), // win-43
      Expanded(child: Column(children: [
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (showLeft) // win-43: Add / media drawer
            Container(
              width: left,
              margin: const EdgeInsets.fromLTRB(10, 8, 0, 0),
              decoration: MA.panel(radius: 12),
              clipBehavior: Clip.antiAlias,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 6, 4),
                  child: Row(children: [
                    const Expanded(child: Text('ADD', style: TextStyle(fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.w800, color: MA.textDim))),
                    IconButton(tooltip: 'Hide', icon: const Icon(Icons.chevron_left_rounded, size: 18), onPressed: () => setState(() => _leftOpen = false)),
                  ]),
                ),
                Expanded(child: AddPanel(c: c)),
              ]),
            ),
          Expanded(
            child: Column(children: [
              Expanded(child: _preview()),
              _DesktopTransport(c: c, toMarker: _toMarker),
            ]),
          ),
          if (_uiRightOpen) // v4-ui: a workspace (or the palette) can hide the panel dock
          SizedBox(
            width: side,
            child: Column(children: [
              _dock(),
              Expanded(child: _panels()),
            ]),
          ),
        ]),
      ),
      MouseRegion(
        cursor: SystemMouseCursors.resizeRow,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (d) => setState(() {
                _timelineH = (tl - d.delta.dy).clamp(150.0, maxTl).toDouble();
                _timelineSize = TimelineSize.normal;
              }),
          child: SizedBox(
            height: 10,
            child: Center(
              child: Container(width: 48, height: 3, decoration: BoxDecoration(color: MA.stroke, borderRadius: BorderRadius.circular(2))),
            ),
          ),
        ),
      ),
      BulkBar(c: c), // BULK (Agent N): bulk action strip above the timeline
      _TimelineBar(c: c, timeline: _timelineKey, size: _timelineSize, onSize: (v) => setState(() => _timelineSize = v)), // win-52
      Padding( // win-58: the whole video, to drag through
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
        child: ClipRRect(borderRadius: BorderRadius.circular(8), child: ScrubBar(c: c, timeline: _timelineKey, height: _scrubH)),
      ),
      _timeline(tl),
      const SizedBox(height: 8),
      _statusBar(), // win-43
    ])),
    ]);
  }

  /// win-60: the project became empty; the full one on disk was not overwritten.
  Widget _keptBanner() => ValueListenableBuilder<Set<String>>(
        valueListenable: c.storage.keptFull,
        builder: (context, kept, _) => !kept.contains(c.project.id)
            ? const SizedBox.shrink()
            : Material(
                color: MA.warning.withValues(alpha: 0.16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Row(children: [
                    const Icon(Icons.shield_outlined, size: 18, color: MA.warning),
                    const SizedBox(width: 10),
                    const Expanded(child: Text('This project is empty now. The full one was not overwritten.')),
                    TextButton(onPressed: () => c.storage.allowEmpty(c.project), child: const Text('Keep it empty')),
                    FilledButton(onPressed: c.bringBackFull, child: const Text('Bring everything back')),
                  ]),
                ),
              ),
      );

  Widget _dropLayer(Widget child) {
    if (!_desktopOs) return child;
    return DropTarget(
      onDragEntered: (_) => setState(() => _dropHover = true),
      onDragExited: (_) => setState(() => _dropHover = false),
      onDragDone: _onDrop,
      child: Stack(children: [
        Positioned.fill(child: child),
        if (_dropHover || _importing)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                margin: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: MA.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: MA.accent2, width: 2),
                ),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    decoration: MA.card(color: MA.surface2),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      _importing
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.file_download_outlined, color: MA.accent2),
                      const SizedBox(width: 10),
                      Text(_importing ? 'Importing…' : 'Drop photos, videos or audio to add them at the playhead'),
                    ]),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _appBar(),
      body: SafeArea(
        top: false,
        child: _dropLayer(Column(children: [
        _keptBanner(), // win-60
        Expanded(child: LayoutBuilder(builder: (context, box) {
          final desktop = _desktopOs ? box.maxWidth >= 900 && box.maxHeight >= 520 : box.maxWidth >= 1280 && box.maxHeight >= 700;
          if (desktop) return _desktop(box);
          final landscape = box.maxWidth > box.maxHeight * 1.1;
          if (landscape) {
            return Row(children: [
              Expanded(
                child: Column(children: [
                  Expanded(child: _preview()),
                  _TransportBar(c: c),
                  BulkPhoneBar(c: c), // BULK (Agent N)
                  _timeline(math.min(190, box.maxHeight * 0.36)),
                  const SizedBox(height: 8),
                ]),
              ),
              SizedBox(
                width: math.min(400, box.maxWidth * 0.42),
                child: Column(children: [
                  _dock(),
                  Expanded(child: _panels()),
                ]),
              ),
            ]);
          }
          return Column(children: [
            Expanded(flex: 5, child: _preview()),
            _TransportBar(c: c),
            BulkPhoneBar(c: c), // BULK (Agent N)
            _timeline(170),
            _dock(),
            Expanded(flex: 5, child: _panels()),
          ]);
        })),
        ])),
      ),
    );
  }
}

class _TransportBar extends StatelessWidget {
  final EditorController c;
  const _TransportBar({required this.c});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: AnimatedBuilder(
        animation: Listenable.merge([c, c.timeNotifier]),
        builder: (context, _) => Row(children: [
          const SizedBox(width: 16),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: formatTime(c.time, c.comp.fps), style: const TextStyle(color: MA.text)),
              TextSpan(text: '  /  ${formatTime(c.comp.duration, c.comp.fps)}', style: const TextStyle(color: MA.textDim)),
            ]),
            style: const TextStyle(fontSize: 12.5, fontFeatures: [FontFeature.tabularFigures()]),
          ),
          const Spacer(),
          IconButton(icon: const Icon(Icons.skip_previous_rounded), onPressed: () => c.seek(0)),
          IconButton(icon: const Icon(Icons.chevron_left_rounded), onPressed: () => c.stepFrames(-1)),
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              c.togglePlay();
            },
            child: Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(gradient: MA.gradient, shape: BoxShape.circle),
              child: Icon(c.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 28),
            ),
          ),
          IconButton(icon: const Icon(Icons.chevron_right_rounded), onPressed: () => c.stepFrames(1)),
          IconButton(
            icon: Icon(Icons.repeat_rounded, color: c.loop ? MA.accent2 : MA.textDim),
            onPressed: () => c.setLoop(!c.loop),
          ),
          const SizedBox(width: 8),
        ]),
      ),
    );
  }
}

/// win-52: minimised (ruler and first track), as dragged, or as tall as it goes.
enum TimelineSize { small, normal, big }

class _ZoomSlider extends StatefulWidget {
  final GlobalKey<TimelineViewState> timeline;
  const _ZoomSlider({required this.timeline});

  @override
  State<_ZoomSlider> createState() => _ZoomSliderState();
}

class _ZoomSliderState extends State<_ZoomSlider> {
  @override
  void initState() {
    super.initState();
    // The timeline is built after this bar: connect once it exists.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.timeline.currentState;
    if (t == null) return const SizedBox(width: 92);
    return SizedBox(
      width: 92,
      child: ValueListenableBuilder<double>(
        valueListenable: t.zoomLevel,
        builder: (context, v, _) => SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            activeTrackColor: MA.accent,
            inactiveTrackColor: MA.surface4,
            thumbColor: MA.accentHi,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
          ),
          child: Slider(value: v, onChanged: t.setZoomLevel),
        ),
      ),
    );
  }
}

/// win-52: the timeline's own bar: view, zoom slider and size.
class _TimelineBar extends StatelessWidget {
  final EditorController c;
  final GlobalKey<TimelineViewState> timeline;
  final TimelineSize size;
  final ValueChanged<TimelineSize> onSize;
  const _TimelineBar({required this.c, required this.timeline, required this.size, required this.onSize});

  Widget _btn(IconData icon, String tip, VoidCallback onTap, {Color? color, double size = 18}) => IconButton(
        tooltip: tip,
        iconSize: size,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 30, height: 28),
        icon: Icon(icon, color: color),
        onPressed: onTap,
      );

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 32,
        child: Row(children: [
          const SizedBox(width: 14),
          const Text('TIMELINE', style: TextStyle(fontSize: 10.5, letterSpacing: 1.4, fontWeight: FontWeight.w800, color: MA.textDim)),
          const SizedBox(width: 12),
          // win-51: tracks (many clips per row) or one layer per row
          ListenableBuilder(
            listenable: TimelineOptions.instance,
            builder: (_, _) {
              final o = TimelineOptions.instance;
              Widget seg(String t, bool on, VoidCallback f) => InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: f,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(color: on ? MA.surface4 : Colors.transparent, borderRadius: BorderRadius.circular(6)),
                      child: Text(t, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: on ? MA.accentHi : MA.textDim)),
                    ),
                  );
              return Row(mainAxisSize: MainAxisSize.min, children: [
                if (o.tracks)
                  _btn(o.hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, o.hidden ? 'Hide switched-off layers' : 'Show switched-off layers too',
                      () => o.setHidden(!o.hidden), size: 18, color: o.hidden ? MA.accent2 : MA.textDim),
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(color: MA.surface2, borderRadius: BorderRadius.circular(8), border: Border.all(color: MA.stroke)),
                  child: Row(children: [
                    seg('Tracks', o.tracks, () => o.setTracks(true)),
                    seg('Layers', !o.tracks, () => o.setTracks(false)),
                  ]),
                ),
                const SizedBox(width: 6),
                _btn(Icons.show_chart_rounded, o.graph ? 'Back to the clips (G)' : 'Graph: curves of the selected layer or camera (G)', () => o.setGraph(!o.graph),
                    color: o.graph ? MA.accentHi : MA.textDim), // win-56
              ]);
            },
          ),
          _btn(Icons.graphic_eq_rounded, 'Auto sound: sounds for everything that moves', () => AutoSoundDialog.open(context, c), color: MA.textDim), // win-56
          const Spacer(),
          // win-52: zoom slider (left = the whole video, right = single frames)
          _btn(Icons.zoom_out_rounded, 'Zoom out (−)', () => timeline.currentState?.zoomBy(1 / 1.4), size: 18),
          _ZoomSlider(timeline: timeline),
          _btn(Icons.zoom_in_rounded, 'Zoom in (+)', () => timeline.currentState?.zoomBy(1.4), size: 18),
          _btn(Icons.fit_screen_outlined, 'Fit the whole video (\\)', () => timeline.currentState?.zoomToFit(), size: 18),
          _btn(size == TimelineSize.small ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              size == TimelineSize.small ? 'Open the timeline' : 'Minimise the timeline',
              () => onSize(size == TimelineSize.small ? TimelineSize.normal : TimelineSize.small), size: 20),
          _btn(size == TimelineSize.big ? Icons.close_fullscreen_rounded : Icons.open_in_full_rounded,
              size == TimelineSize.big ? 'Normal timeline' : 'Maximise the timeline',
              () => onSize(size == TimelineSize.big ? TimelineSize.normal : TimelineSize.big), size: 16),
          const SizedBox(width: 8),
        ]),
      );
}

/// Transport bar for the PC layout: time, shuttle, loop and timeline zoom.
class _DesktopTransport extends StatelessWidget {
  final EditorController c;
  final void Function(int dir) toMarker; // win-58
  const _DesktopTransport({required this.c, required this.toMarker});

  Widget _btn(IconData icon, String tip, VoidCallback onTap, {Color? color, double size = 22}) => IconButton(
        tooltip: tip,
        iconSize: size,
        visualDensity: VisualDensity.compact,
        icon: Icon(icon, color: color),
        onPressed: onTap,
      );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: AnimatedBuilder(
        animation: Listenable.merge([c, c.timeNotifier]),
        builder: (context, _) => Row(children: [
          const SizedBox(width: 16),
          const Spacer(),
          _btn(Icons.first_page_rounded, 'Start (Home)', () => c.seek(0)),
          _btn(Icons.skip_previous_rounded, 'Previous marker (Page Up)', () => toMarker(-1)), // win-58
          _btn(Icons.fast_rewind_rounded, 'Shuttle back (J)', () => c.shuttle(-1)),
          _btn(Icons.chevron_left_rounded, 'Previous frame (←)', () => c.stepFrames(-1)),
          const SizedBox(width: 4),
          Tooltip(
            message: 'Play / pause (Space)',
            child: Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: Ink(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(gradient: MA.gradient, shape: BoxShape.circle),
                child: InkWell(
                  onTap: c.togglePlay,
                  child: Icon(c.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 26),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          _btn(Icons.chevron_right_rounded, 'Next frame (→)', () => c.stepFrames(1)),
          _btn(Icons.fast_forward_rounded, 'Shuttle forward (L)', () => c.shuttle(1)),
          _btn(Icons.skip_next_rounded, 'Next marker (Page Down)', () => toMarker(1)), // win-58
          _btn(Icons.last_page_rounded, 'End (End)', () => c.seek(c.comp.duration)),
          _btn(Icons.repeat_rounded, 'Loop', () => c.setLoop(!c.loop), color: c.loop ? MA.accent2 : MA.textDim),
          _btn(Icons.join_inner_rounded, 'Check the join: plays the nearest cut 3 times (Shift+J)', c.playJoin, size: 19, color: MA.textDim), // win-51
          if (c.playing && c.rate != 1)
            Text('${c.rate > 0 ? '' : '−'}${c.rate.abs().round()}×', style: const TextStyle(color: MA.gold, fontWeight: FontWeight.w700)),
          const Spacer(),
          const SizedBox(width: 8),
        ]),
      ),
    );
  }
}
