import 'dart:io';

import 'package:flutter/material.dart';

import '../../platform/win_tools.dart';
import '../theme.dart';
import 'tokens.dart';

/// v4-ui: a workspace = a saved layout of the editor's existing panels.
///
/// It only shows / hides and sizes what is already there: the left "Add"
/// drawer, the right panel dock (and which of its tabs is in front) and the
/// timeline height. Switching never changes the project.
class MWorkspace {
  final String id;
  final String label;
  final String hint;
  final IconData icon;

  /// Left "Add" drawer open (desktop layout).
  final bool left;

  /// Right panel dock visible (desktop layout).
  final bool right;

  /// Dock tab in front: 0 Add, 1 Edit, 2 Camera, 3 Effects, 4 AI.
  final int tab;

  /// Timeline height in logical px (the editor clamps it to the window).
  final double timeline;

  const MWorkspace({
    required this.id,
    required this.label,
    required this.hint,
    required this.icon,
    required this.left,
    required this.right,
    required this.tab,
    required this.timeline,
  });
}

class MWorkspaces {
  static const tabAdd = 0, tabEdit = 1, tabCamera = 2, tabEffects = 3, tabAi = 4;

  static const edit = MWorkspace(
    id: 'edit',
    label: 'Edit',
    hint: 'Add drawer, layer properties, medium timeline',
    icon: Icons.tune_rounded,
    left: true,
    right: true,
    tab: tabEdit,
    timeline: 250,
  );
  static const animate = MWorkspace(
    id: 'animate',
    label: 'Animate',
    hint: 'Tall timeline for keyframes, layer properties beside the viewer',
    icon: Icons.auto_graph_rounded,
    left: false,
    right: true,
    tab: tabEdit,
    timeline: 360,
  );
  static const maps = MWorkspace(
    id: 'maps',
    label: 'Maps',
    hint: 'Add drawer for geo maps, camera panel in front',
    icon: Icons.public_rounded,
    left: true,
    right: true,
    tab: tabCamera,
    timeline: 220,
  );
  static const colour = MWorkspace(
    id: 'colour',
    label: 'Colour',
    hint: 'Biggest viewer, looks and effects in front, short timeline',
    icon: Icons.palette_outlined,
    left: false,
    right: true,
    tab: tabEffects,
    timeline: 170,
  );
  static const audio = MWorkspace(
    id: 'audio',
    label: 'Audio',
    hint: 'Tallest timeline for voice-over, music and SFX; volume in the Edit tab',
    icon: Icons.graphic_eq_rounded,
    left: false,
    right: true,
    tab: tabEdit,
    timeline: 420,
  );

  static const List<MWorkspace> all = [edit, animate, maps, colour, audio];

  /// The workspace with [id]; unknown ids give [edit].
  static MWorkspace byId(String? id) {
    for (final w in all) {
      if (w.id == id) return w;
    }
    return edit;
  }
}

/// Remembers the last workspace in the app's settings folder
/// (`<app support>/settings/workspace.txt`, next to `export_dir.txt`, the
/// same mechanism the export screen uses for its folder).
class WorkspaceStore {
  static String? _cached;

  static Future<File> _file() async => File('${(await WinTools.dataDir('settings')).path}${Platform.pathSeparator}workspace.txt');

  /// The saved workspace id (default: `edit`). Never throws.
  static Future<String> load() async {
    final c = _cached;
    if (c != null) return c;
    String id = MWorkspaces.edit.id;
    try {
      final f = await _file();
      if (await f.exists()) {
        final v = (await f.readAsString()).trim();
        if (v.isNotEmpty) id = MWorkspaces.byId(v).id;
      }
    } catch (_) {
      // No settings folder (tests, first run): keep the default.
    }
    _cached = id;
    return id;
  }

  /// Saves [id] (kept in memory even when the file cannot be written).
  static Future<void> save(String id) async {
    _cached = id;
    try {
      await (await _file()).writeAsString(id);
    } catch (_) {}
  }
}

/// Top-bar pill that shows the current workspace and switches it.
class WorkspaceSwitcher extends StatelessWidget {
  final String current;
  final ValueChanged<MWorkspace> onPick;
  const WorkspaceSwitcher({super.key, required this.current, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final now = MWorkspaces.byId(current);
    return PopupMenuButton<String>(
      tooltip: 'Workspace',
      position: PopupMenuPosition.under,
      onSelected: (id) => onPick(MWorkspaces.byId(id)),
      itemBuilder: (_) => [
        for (final w in MWorkspaces.all)
          PopupMenuItem<String>(
            value: w.id,
            height: 44,
            child: Row(children: [
              Icon(w.icon, size: 17, color: w.id == now.id ? MA.accentHi : MA.textDim),
              const SizedBox(width: MSpace.md),
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(w.label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: w.id == now.id ? MA.accentHi : MA.text)),
                  Text(w.hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: MType.caption),
                ]),
              ),
              if (w.id == now.id) const Icon(Icons.check_rounded, size: 16, color: MA.accent),
            ]),
          ),
      ],
      child: Container(
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: MA.surface2, borderRadius: BorderRadius.circular(MRadius.pill), border: Border.all(color: MA.stroke)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(now.icon, size: 15, color: MA.accent),
          const SizedBox(width: 6),
          Text(now.label, style: const TextStyle(fontSize: 11.5, color: MA.text, fontWeight: FontWeight.w600)),
          const SizedBox(width: 2),
          const Icon(Icons.expand_more_rounded, size: 15, color: MA.textDim),
        ]),
      ),
    );
  }
}
