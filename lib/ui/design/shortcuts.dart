import 'package:flutter/material.dart';

import '../theme.dart';
import 'fuzzy.dart';
import 'tokens.dart';
import 'widgets.dart';

/// v4-ui: the central shortcut map.
///
/// One list that the cheat sheet ([ShortcutSheet]), tooltips ([MTooltip]) and
/// the command palette read from. The key handling itself still lives in
/// `editor_screen.dart` (`_onKey`); when a shortcut is added or changed
/// there, add or change its row here.
class MShortcut {
  /// Stable id, e.g. `play`, `split`, `palette`.
  final String id;

  /// How the keys are shown, e.g. `Ctrl+K`, `J  K  L`.
  final String keys;
  final String label;
  final String category;
  const MShortcut(this.id, this.keys, this.label, this.category);
}

class MShortcuts {
  static const playback = 'Playback';
  static const timeline = 'Timeline';
  static const layers = 'Layers';
  static const viewer = 'Viewer';
  static const selection = 'Selection';
  static const project = 'Project';
  static const mouse = 'Mouse';
  static const more = 'More';

  static const categories = [project, playback, timeline, layers, selection, viewer, mouse];

  static const List<MShortcut> all = [
    // Project
    MShortcut('palette', 'Ctrl+K', 'Command palette: search and run any action', project),
    MShortcut('shortcuts', 'F1 or /', 'This cheat sheet', project),
    MShortcut('save_export', 'Ctrl+S / Ctrl+E', 'Save / export', project),
    MShortcut('import', 'Ctrl+I', 'Import photos, videos or audio', project),
    MShortcut('undo_redo', 'Ctrl+Z / Ctrl+Y', 'Undo / redo', project),
    MShortcut('fps_meter', 'Ctrl+Shift+F', 'Preview FPS meter', project),
    // Playback
    MShortcut('play', 'Space', 'Play / pause', playback),
    MShortcut('shuttle', 'J  K  L', 'Shuttle back / stop / forward (press again = faster)', playback),
    MShortcut('frame_arrows', '← →', 'Previous / next frame (Shift = 1 s); with a layer selected: nudge', playback),
    MShortcut('frame_step', ',  .', 'Previous / next frame', playback),
    MShortcut('start_end', 'Home / End', 'Go to start / end', playback),
    MShortcut('markers', 'Page Up / Page Down', 'Previous / next marker', playback), // win-58
    MShortcut('fullscreen', 'F', 'Full screen preview', playback),
    // Timeline
    MShortcut('zoom', '+ / −', 'Timeline zoom in / out', timeline),
    MShortcut('zoom_fit', '\\ or Ctrl+0', 'Fit the whole video in the timeline', timeline),
    MShortcut('zoom_wheel', 'Ctrl + wheel', 'Zoom the timeline at the mouse', timeline),
    MShortcut('scroll_wheel', 'Shift + wheel', 'Scroll the timeline sideways', timeline),
    MShortcut('comp_up', 'U', 'Inside a precomp: up one composition (Esc with nothing selected does the same)', timeline),
    // Layers
    MShortcut('split', 'S', 'Split selected layer at the playhead', layers),
    MShortcut('nudge', '↑ ↓ ← →', 'Nudge selected layer 1 px (Shift = 10 px)', layers),
    MShortcut('duplicate', 'Ctrl+D', 'Duplicate layer', layers),
    MShortcut('delete', 'Delete', 'Delete layer', layers),
    MShortcut('layer_menu', 'Right-click', 'Layer menu', layers),
    MShortcut('toggle_3d', 'Shift+3', 'Make the selection 3D / 2D', layers),
    // Selection
    MShortcut('deselect', 'Esc', 'Deselect', selection),
    MShortcut('select_toggle', 'Ctrl/Cmd + click', 'Add / remove a layer from the selection (timeline and preview)', selection),
    MShortcut('select_range', 'Shift + click', 'Select a range of layers (timeline); add to the selection (preview)', selection),
    MShortcut('select_marquee', 'Drag on empty area', 'Rubber-band select (timeline and preview; Ctrl/Shift adds)', selection),
    MShortcut('select_all', 'Ctrl+A', 'Select all layers of the open comp', selection),
    MShortcut('copy_paste', 'Ctrl+C / X / V', 'Copy / cut / paste layers (paste at the playhead; works across comps and projects)', selection),
    MShortcut('paste_in_place', 'Ctrl+Shift+V', 'Paste layers at their original time', selection),
    MShortcut('group', 'Ctrl+G', 'Group the selection into a null parent', selection),
    MShortcut('precompose', 'Ctrl+Shift+C', 'Precompose the selection', selection),
    // Viewer
    MShortcut('gizmo', 'W / E / R', 'Viewer: move / rotate / scale gizmo', viewer),
    MShortcut('camera_tool', 'C', 'Viewer: camera tools (orbit → pan → dolly)', viewer),
    MShortcut('gizmo_space', 'X', 'Gizmo axes: world / local', viewer),
    // Mouse
    MShortcut('drag_clip', 'Drag a selected clip', 'Moves every selected clip in time (Alt+drag duplicates)', mouse),
    MShortcut('drag_preview', 'Drag in the preview', 'Moves every selected layer (pinch: scale/rotate around the selection centre)', mouse),
    MShortcut('alt_wheel', 'Alt + wheel', 'Scale the selection in the preview (Alt+Shift+wheel rotates)', mouse),
    MShortcut('multi_menu', 'Right-click', 'With several layers selected: the multi-layer menu', mouse),
  ];

  static MShortcut? byId(String id) {
    for (final s in all) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// The keys of shortcut [id] ("Ctrl+K"), or null. Handy for tooltips.
  static String? keysOf(String id) => byId(id)?.keys;

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');

  /// [all] plus any `(keys, description)` row of [legacy] that the central
  /// map does not have yet (so a shortcut added only to the old list in
  /// `editor_screen.dart` still shows, under "More").
  static List<MShortcut> merged(List<(String, String)> legacy) {
    final known = <String>{for (final s in all) '${_norm(s.keys)}|${_norm(s.label)}'};
    final knownKeys = <String>{for (final s in all) _norm(s.keys)};
    final out = List<MShortcut>.of(all);
    int n = 0;
    for (final (k, d) in legacy) {
      if (known.contains('${_norm(k)}|${_norm(d)}')) continue;
      // Same keys already documented with a newer wording: keep the central one.
      if (knownKeys.contains(_norm(k))) continue;
      out.add(MShortcut('legacy_${n++}', k, d, more));
    }
    return out;
  }

  /// Fuzzy search over keys, label and category. Empty query = everything.
  static List<MShortcut> search(String query, {List<MShortcut> source = all}) =>
      mFuzzyRank<MShortcut>(query, source, (s) => '${s.label} ${s.keys} ${s.category}');
}

/// Searchable keyboard & mouse cheat sheet.
class ShortcutSheet extends StatefulWidget {
  final List<(String, String)> legacy;
  const ShortcutSheet({super.key, this.legacy = const []});

  static Future<void> show(BuildContext context, {List<(String, String)> legacy = const []}) => showDialog<void>(
        context: context,
        barrierColor: MA.scrim,
        builder: (_) => ShortcutSheet(legacy: legacy),
      );

  @override
  State<ShortcutSheet> createState() => _ShortcutSheetState();
}

class _ShortcutSheetState extends State<ShortcutSheet> {
  final _query = TextEditingController();
  late final List<MShortcut> _source = MShortcuts.merged(widget.legacy);

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Widget _row(MShortcut s) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 168, child: Align(alignment: Alignment.centerLeft, child: MKbd(s.keys))),
          const SizedBox(width: MSpace.sm),
          Expanded(child: Text(s.label, style: MType.bodyDim)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final q = _query.text;
    final hits = MShortcuts.search(q, source: _source);
    final rows = <Widget>[];
    if (q.trim().isEmpty) {
      for (final cat in [...MShortcuts.categories, MShortcuts.more]) {
        final inCat = [for (final s in hits) if (s.category == cat) s];
        if (inCat.isEmpty) continue;
        rows.add(Padding(
          padding: EdgeInsets.only(top: rows.isEmpty ? 0.0 : MSpace.lg, bottom: MSpace.xs),
          child: Text(cat.toUpperCase(), style: MType.overline.copyWith(color: MA.accent)),
        ));
        rows.addAll([for (final s in inCat) _row(s)]);
      }
    } else {
      rows.addAll([for (final s in hits) _row(s)]);
    }
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(MSpace.xl, MSpace.lg, MSpace.xl, MSpace.md),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.keyboard_alt_outlined, size: 18, color: MA.accent),
              const SizedBox(width: MSpace.sm),
              const Expanded(child: Text('Keyboard & mouse', style: MType.title)),
              Text('${hits.length} shortcuts', style: MType.caption),
            ]),
            const SizedBox(height: MSpace.md),
            TextField(
              controller: _query,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Search shortcuts (try "split", "zoom" or "ctrl")',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
              ),
            ),
            const SizedBox(height: MSpace.md),
            Flexible(
              child: rows.isEmpty
                  ? const MEmptyState(icon: Icons.search_off_rounded, title: 'No shortcut matches', message: 'Try a shorter word, or a key name such as "shift".', compact: true)
                  : ListView(shrinkWrap: true, children: rows),
            ),
            const SizedBox(height: MSpace.sm),
            Row(children: [
              const Expanded(child: Text('Every action is also in the command palette.', style: MType.caption)),
              const MKbd('Ctrl+K'),
              const SizedBox(width: MSpace.md),
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
            ]),
          ]),
        ),
      ),
    );
  }
}
