import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ai/command_spec.dart';
import '../../core/commands/edit_commands.dart';
import '../../core/model/effects_catalog.dart';
import '../../core/model/layer.dart';
import '../../core/presets/components.dart';
import '../../core/presets/doc_transitions.dart';
import '../../core/presets/motion_presets.dart';
import '../../core/presets/templates.dart';
import '../../state/editor_controller.dart';
import '../audio/sound_sheet.dart';
import '../captions_sheet.dart';
import '../command_console.dart';
import '../director_screen.dart';
import '../doc_kit_sheet.dart';
import '../library/library_sheet.dart';
import '../library/template_gallery.dart';
import '../preview/fullscreen_preview.dart';
import '../theme.dart';
import 'fuzzy.dart';
import 'shortcuts.dart';
import 'tokens.dart';
import 'widgets.dart';

/// v4-ui: one thing the command palette can run.
class PaletteAction {
  final String label;

  /// Shown as a tag on the right: "Edit op", "Effect", "Template"…
  final String group;
  final IconData icon;
  final VoidCallback run;

  /// Shortcut hint ("Ctrl+E").
  final String? hint;

  /// Extra words the search should find (op name, ids, synonyms).
  final String keywords;

  const PaletteAction(this.label, this.group, this.icon, this.run, {this.hint, this.keywords = ''});

  String get searchText => '$label $group $keywords';
}

/// v4-ui: the Ctrl+K overlay. Type to fuzzy-search, ↑ ↓ to move, Enter to
/// run, Esc to close. Self-contained: give it a list of [PaletteAction]s.
class CommandPalette extends StatefulWidget {
  final List<PaletteAction> actions;
  const CommandPalette({super.key, required this.actions});

  /// Opens the palette and runs the picked action after it has closed.
  static Future<void> open(BuildContext context, List<PaletteAction> actions) async {
    final picked = await showDialog<PaletteAction>(
      context: context,
      barrierColor: MA.scrim,
      builder: (_) => CommandPalette(actions: actions),
    );
    picked?.run();
  }

  @override
  State<CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<CommandPalette> {
  static const double _rowH = 42;
  static const int _maxRows = 300;

  final _query = TextEditingController();
  final _scroll = ScrollController();
  List<PaletteAction> _results = const [];
  int _sel = 0;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _results = _rank('');
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<PaletteAction> _rank(String q) => mFuzzyRank<PaletteAction>(q, widget.actions, (a) => a.searchText, limit: _maxRows);

  void _onQuery(String q) {
    setState(() {
      _results = _rank(q);
      _sel = 0;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _move(int d) {
    if (_results.isEmpty) return;
    final int next = (_sel + d).clamp(0, _results.length - 1).toInt();
    if (next == _sel) return;
    setState(() => _sel = next);
    if (!_scroll.hasClients) return;
    final double top = next * _rowH;
    final double view = _scroll.position.viewportDimension;
    final double off = _scroll.offset;
    if (top < off) {
      _scroll.jumpTo(top);
    } else if (top + _rowH > off + view) {
      _scroll.jumpTo(top + _rowH - view);
    }
  }

  void _run(PaletteAction a) {
    if (_done) return;
    _done = true;
    Navigator.pop(context, a);
  }

  void _submit() {
    if (_results.isEmpty) return;
    _run(_results[_sel.clamp(0, _results.length - 1).toInt()]);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown) {
      _move(1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      _move(-1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.pageDown) {
      _move(8);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.pageUp) {
      _move(-8);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _row(int i) {
    final a = _results[i];
    final on = i == _sel;
    final hint = a.hint;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => _run(a),
        child: Container(
          height: _rowH,
          padding: const EdgeInsets.symmetric(horizontal: MSpace.lg),
          decoration: BoxDecoration(
            color: on ? MA.accent.withValues(alpha: 0.12) : Colors.transparent,
            border: Border(left: BorderSide(color: on ? MA.accent : Colors.transparent, width: 2)),
          ),
          child: Row(children: [
            Icon(a.icon, size: 17, color: on ? MA.accentHi : MA.textDim),
            const SizedBox(width: MSpace.md),
            Expanded(
              child: Text(
                a.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: MA.fontFamily, fontSize: 13, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: MA.text),
              ),
            ),
            if (hint != null && hint.isNotEmpty) ...[MKbd(hint), const SizedBox(width: MSpace.sm)],
            Text(a.group, style: MType.caption),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: const EdgeInsets.fromLTRB(24, 72, 24, 24),
      backgroundColor: MA.surface2,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660, maxHeight: 520),
        child: Focus(
          onKeyEvent: _onKey,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(MSpace.md, MSpace.md, MSpace.md, MSpace.sm),
              child: TextField(
                controller: _query,
                autofocus: true,
                onChanged: _onQuery,
                onSubmitted: (_) => _submit(),
                textInputAction: TextInputAction.go,
                style: const TextStyle(fontFamily: MA.fontFamily, fontSize: 14.5, color: MA.text),
                decoration: const InputDecoration(
                  hintText: 'Search actions, effects, components, templates…',
                  prefixIcon: Icon(Icons.search_rounded, size: 19, color: MA.accent),
                ),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: _results.isEmpty
                  ? const MEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Nothing matches',
                      message: 'Try fewer letters, or the name of an effect, a component or an edit op.',
                      compact: true,
                    )
                  : ListView.builder(
                      controller: _scroll,
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: MSpace.xs),
                      itemExtent: _rowH,
                      itemCount: _results.length,
                      itemBuilder: (_, i) => _row(i),
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MSpace.lg, vertical: MSpace.sm),
              child: Row(children: [
                const MKbd('↑ ↓'),
                const SizedBox(width: 6),
                const Text('move', style: MType.caption),
                const SizedBox(width: MSpace.md),
                const MKbd('Enter'),
                const SizedBox(width: 6),
                const Text('run', style: MType.caption),
                const SizedBox(width: MSpace.md),
                const MKbd('Esc'),
                const SizedBox(width: 6),
                const Text('close', style: MType.caption),
                const Spacer(),
                Text('${_results.length} of ${widget.actions.length}', style: MType.caption),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// v4-ui: builds the editor's palette entries: every edit op, effect,
/// component, template, transition and look, plus panels and transport.
/// Editor-private actions (export, dock tabs, workspaces…) come in as [extra].
class EditorPalette {
  static const _opLabels = <String, String>{
    'add_layer': 'Add layer (text)',
    'remove_layer': 'Remove layer',
    'duplicate_layer': 'Duplicate layer',
    'split_layer': 'Split layer at the playhead',
    'animate_in': 'Animate in (fade)',
    'animate_out': 'Animate out (fade)',
    'apply_style': 'Apply look (cinematic doc)',
    'parallax_rig': 'Parallax rig (all layers)',
    'set_camera_mode': 'Camera mode (3D)',
    'camera_move': 'Camera move (push in)',
    'add_geo': 'Add geo map (India fly-in)',
    'set_comp': 'Composition settings',
    'batch': 'Run a batch of commands',
  };

  /// Ops whose default needs the selected layer.
  static const _layerOps = {'remove_layer', 'duplicate_layer', 'split_layer', 'animate_in', 'animate_out'};

  /// "split_layer" → "Split layer". A few ops get a clearer label.
  static String opLabel(String op) {
    final fixed = _opLabels[op];
    if (fixed != null) return fixed;
    final words = op.split('_').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return op;
    final first = words.first;
    words[0] = first[0].toUpperCase() + first.substring(1);
    return words.join(' ').replaceAll(' 3d', ' 3D').replaceAll(' sfx', ' SFX').replaceAll(' dof', ' DOF');
  }

  /// The command the palette runs for [op] without asking anything, built
  /// the way the Add panel builds its defaults. Null = the op needs
  /// parameters the palette cannot guess (it then opens [OpParamsDialog]).
  ///
  /// [layer] = selected layer id, [stack] = layer ids back to front (for
  /// the parallax rig).
  static Map<String, dynamic>? defaultCommand(String op, {required double time, String? layer, List<String> stack = const []}) {
    switch (op) {
      case 'add_layer':
        return {'op': 'add_layer', 'type': 'text', 'text': 'Your Title', 'start': time};
      case 'remove_layer':
      case 'duplicate_layer':
        return layer == null ? null : {'op': op, 'layer': layer};
      case 'split_layer':
        return layer == null ? null : {'op': op, 'layer': layer, 'time': time};
      case 'animate_in':
      case 'animate_out':
        return layer == null ? null : {'op': op, 'layer': layer, 'preset': 'fade'};
      case 'apply_style':
        return {'op': 'apply_style', 'style': 'cinematic_doc'};
      case 'parallax_rig':
        return stack.isEmpty ? null : {'op': 'parallax_rig', 'layers': stack, 'depth': 500, 'push': 350, 'start': time, 'duration': 4};
      case 'set_camera_mode':
        return {'op': 'set_camera_mode', 'mode': '3d'};
      case 'camera_move':
        return {'op': 'camera_move', 'preset': 'push_in', 'start': time, 'duration': 3};
      case 'add_geo':
        return {
          'op': 'add_geo',
          'style': 'dark_political',
          'projection': 'equirectangular',
          'highlight': [
            {'code': 'India', 'extrude': 18},
          ],
          'start': time,
          'is3d': false,
          'reveal': {'start': time + 2.2, 'duration': 1.5},
          'fly': {'from': [20, 20], 'from_zoom': 1, 'to': 'India', 'start': time, 'duration': 2.5},
        };
    }
    return null;
  }

  /// The line of the command reference that documents [op], if any.
  static String? specFor(String op) {
    for (final line in commandSpec.split('\n')) {
      final t = line.trim();
      if (t.isEmpty) continue;
      for (final part in t.split(' | ')) {
        final p = part.trim();
        if (p.startsWith('$op {') || p.startsWith('$op /')) {
          return p.length > 520 ? '${p.substring(0, 520)}…' : p;
        }
      }
    }
    return null;
  }

  static List<PaletteAction> actions(BuildContext context, EditorController c, {List<PaletteAction> extra = const []}) {
    void toast(String m, [MToastKind kind = MToastKind.warning]) {
      if (context.mounted) MToast.show(context, m, kind: kind);
    }

    void run(Map<String, dynamic> cmd, {bool selectCreated = false}) {
      try {
        final r = c.run(cmd);
        if (selectCreated && r.createdIds.isNotEmpty) c.select(r.createdIds.first);
      } on CommandError catch (e) {
        toast(e.message, MToastKind.error);
      } catch (e) {
        toast('$e', MToastKind.error);
      }
    }

    Layer? need() {
      final l = c.selectedLayer;
      if (l == null) toast('Select a layer first');
      return l;
    }

    List<String> stack() => [
          for (final l in c.comp.layers.reversed)
            if (l.type != LayerType.nullObject && l.type != LayerType.audio) l.id,
        ];

    void runOp(String op) {
      final cmd = defaultCommand(op, time: c.time, layer: c.selectedLayerId, stack: stack());
      if (cmd != null) {
        run(cmd, selectCreated: op == 'add_layer' || op == 'add_geo');
        return;
      }
      if (_layerOps.contains(op)) {
        toast('Select a layer first');
        return;
      }
      if (op == 'add_component') {
        if (context.mounted) DocKitSheet.open(context, c);
        return;
      }
      if (context.mounted) OpParamsDialog.open(context, c, op);
    }

    void sheet(void Function(BuildContext ctx) open) {
      if (context.mounted) open(context);
    }

    final out = <PaletteAction>[
      ...extra,
      // Transport & history
      PaletteAction('Play / pause', 'Playback', Icons.play_arrow_rounded, c.togglePlay, hint: MShortcuts.keysOf('play')),
      PaletteAction('Go to start', 'Playback', Icons.first_page_rounded, () => c.seek(0), hint: 'Home'),
      PaletteAction('Go to end', 'Playback', Icons.last_page_rounded, () => c.seek(c.comp.duration), hint: 'End'),
      PaletteAction('Full screen preview', 'Playback', Icons.fullscreen_rounded, () => sheet((ctx) => FullscreenPreview.open(ctx, c)), hint: 'F'),
      PaletteAction('Undo', 'History', Icons.undo_rounded, c.undo, hint: 'Ctrl+Z'),
      PaletteAction('Redo', 'History', Icons.redo_rounded, c.redo, hint: 'Ctrl+Y'),
      PaletteAction('Save project', 'Project', Icons.save_outlined, () {
        c.save().then((_) => toast('Saved', MToastKind.success));
      }, hint: 'Ctrl+S'),
      PaletteAction('Select all layers', 'Selection', Icons.select_all_rounded, c.selectAll, hint: 'Ctrl+A'),
      PaletteAction('Deselect', 'Selection', Icons.deselect_rounded, c.clearSelection, hint: 'Esc'),
      PaletteAction('Select camera', 'Selection', Icons.videocam_outlined, c.selectCamera),
      // Panels & tools
      PaletteAction('Open asset library', 'Panel', Icons.photo_library_outlined, () => sheet((ctx) => LibrarySheet.open(ctx, c)), keywords: 'media assets'),
      PaletteAction('Open templates', 'Panel', Icons.dashboard_customize_outlined, () => sheet((ctx) => TemplateGallery.open(ctx, c)), keywords: 'scenes gallery'),
      PaletteAction('Open Director (AI makes the video)', 'Panel', Icons.movie_creation_outlined, () => sheet((ctx) => DirectorScreen.open(ctx, c)), keywords: 'ai script'),
      PaletteAction('Open sound FX, beats & mix', 'Panel', Icons.graphic_eq_rounded, () => sheet((ctx) => SoundSheet.open(ctx, c)), keywords: 'audio sfx music'),
      PaletteAction('Open auto captions', 'Panel', Icons.closed_caption_outlined, () => sheet((ctx) => CaptionsSheet.open(ctx, c)), keywords: 'subtitles'),
      PaletteAction('Open Doc Kit (components)', 'Panel', Icons.article_outlined, () => sheet((ctx) => DocKitSheet.open(ctx, c)), keywords: 'components documentary'),
      PaletteAction('Open shapes', 'Panel', Icons.category_outlined, () => sheet((ctx) => DocKitSheet.open(ctx, c, shapes: true)), keywords: 'rect ellipse arrow line star'),
      PaletteAction('Open edit command console', 'Panel', Icons.terminal_rounded, () => sheet((ctx) => CommandConsole.open(ctx, c)), keywords: 'json developer'),
      // Quick adds (same defaults as the Add panel)
      PaletteAction('Add text layer', 'Add', Icons.text_fields, () => run({'op': 'add_layer', 'type': 'text', 'text': 'Your Title', 'start': c.time}, selectCreated: true), keywords: 'title'),
      PaletteAction('Add solid layer', 'Add', Icons.square_outlined, () => run({'op': 'add_layer', 'type': 'solid', 'color': '#1E2A44', 'start': c.time}, selectCreated: true), keywords: 'background colour color'),
      PaletteAction('Add null controller', 'Add', Icons.control_camera, () => run({'op': 'add_layer', 'type': 'null', 'name': 'Controller', 'start': c.time}, selectCreated: true), keywords: 'parent'),
      // Camera
      for (final (mode, label) in const [('off', 'off'), ('2d', '2D'), ('3d', '3D')])
        PaletteAction('Camera mode: $label', 'Camera', Icons.videocam_outlined, () => run({'op': 'set_camera_mode', 'mode': mode}), keywords: 'set_camera_mode'),
      for (final (preset, label) in const [
        ('push_in', 'Push in'),
        ('pull_out', 'Pull out'),
        ('orbit', 'Orbit'),
        ('dolly_zoom', 'Dolly zoom'),
        ('drone_reveal', 'Drone reveal'),
        ('truck', 'Truck'),
        ('pedestal', 'Pedestal'),
        ('pan_2d', 'Pan (2D)'),
        ('zoom_in_2d', 'Zoom in (2D)'),
        ('zoom_out_2d', 'Zoom out (2D)'),
      ])
        PaletteAction('Camera move: $label', 'Camera', Icons.switch_video_outlined, () => run({'op': 'camera_move', 'preset': preset, 'start': c.time, 'duration': 3}), keywords: 'camera_move $preset'),
      // Every edit op
      for (final op in EditCommands.ops)
        PaletteAction(opLabel(op), 'Edit op', Icons.bolt_rounded, () => runOp(op), keywords: op),
      // Looks
      for (final st in MotionPresets.styles)
        PaletteAction('Look: ${MotionPresets.styleLabel(st)}', 'Look', Icons.palette_outlined, () => run({'op': 'apply_style', 'style': st}), keywords: 'apply_style style grade $st'),
      // Effects (on the selected layer)
      for (final def in EffectsCatalog.all)
        PaletteAction('Effect: ${def.label}', 'Effect', Icons.auto_fix_high_outlined, () {
          final l = need();
          if (l != null) run({'op': 'add_effect', 'layer': l.id, 'effect': def.type});
        }, keywords: 'add_effect ${def.type} ${EffectsCatalog.categoryLabel(def.category)}'),
      // Components (open the Doc Kit form for that component)
      for (final t in Components.types)
        PaletteAction('Component: ${Components.label(t)}', 'Component', Icons.widgets_outlined, () => sheet((ctx) => DocKitSheet.open(ctx, c, component: t)), keywords: 'add_component $t'),
      // Templates (open the gallery on the template's category)
      for (final t in SceneTemplates.available)
        PaletteAction('Template: ${t.name}', 'Template', Icons.dashboard_customize_outlined, () => sheet((ctx) => TemplateGallery.open(ctx, c, category: t.category)), keywords: '${t.category} ${t.id}'),
      // Layer in / out animations
      for (final p in MotionPresets.transitions) ...[
        PaletteAction('Animate in: ${MotionPresets.transitionLabel(p)}', 'Transition', Icons.login_rounded, () {
          final l = need();
          if (l != null) run({'op': 'animate_in', 'layer': l.id, 'preset': p});
        }, keywords: 'animate_in $p'),
        PaletteAction('Animate out: ${MotionPresets.transitionLabel(p)}', 'Transition', Icons.logout_rounded, () {
          final l = need();
          if (l != null) run({'op': 'animate_out', 'layer': l.id, 'preset': p});
        }, keywords: 'animate_out $p'),
      ],
      // Shot-to-shot transitions (between two selected layers)
      for (final d in DocTransitions.catalog)
        PaletteAction('Transition: ${d.label}', 'Transition', Icons.compare_arrows_rounded, () {
          final ids = c.selectedLayerIds;
          if (ids.length != 2) {
            toast('Select two layers: the outgoing one first, then Ctrl+click the incoming one');
            return;
          }
          run({'op': 'transition', 'from': ids[0], 'to': ids[1], 'type': d.id});
        }, keywords: 'transition ${d.id}'),
    ];
    return out;
  }
}

/// v4-ui: asks for the parameters of an edit op as JSON (prefilled with the
/// op and the selected layer) and runs it. Used by the palette for ops that
/// have no sensible default.
class OpParamsDialog extends StatefulWidget {
  final EditorController c;
  final String op;
  const OpParamsDialog({super.key, required this.c, required this.op});

  static Future<void> open(BuildContext context, EditorController c, String op) => showDialog<void>(
        context: context,
        barrierColor: MA.scrim,
        builder: (_) => OpParamsDialog(c: c, op: op),
      );

  @override
  State<OpParamsDialog> createState() => _OpParamsDialogState();
}

class _OpParamsDialogState extends State<OpParamsDialog> {
  late final TextEditingController _ctl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final sel = widget.c.selectedLayerId;
    final seed = <String, dynamic>{'op': widget.op, if (sel != null) 'layer': sel};
    _ctl = TextEditingController(text: const JsonEncoder.withIndent('  ').convert(seed));
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _run() {
    try {
      final cmd = EditCommands.parse(_ctl.text);
      widget.c.run(cmd);
      Navigator.pop(context);
    } on CommandError catch (e) {
      setState(() => _error = e.message);
    } on FormatException catch (e) {
      setState(() => _error = 'Invalid JSON: ${e.message}');
    } catch (e) {
      setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final spec = EditorPalette.specFor(widget.op);
    final err = _error;
    return AlertDialog(
      title: Text(EditorPalette.opLabel(widget.op)),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (spec != null) ...[
              Text(spec, style: MType.caption),
              const SizedBox(height: MSpace.md),
            ],
            TextField(
              controller: _ctl,
              autofocus: true,
              minLines: 4,
              maxLines: 12,
              style: const TextStyle(fontFamily: 'Roboto Mono', fontSize: 12.5, color: MA.text),
              decoration: const InputDecoration(hintText: '{"op": "…"}'),
            ),
            if (err != null) ...[
              const SizedBox(height: MSpace.sm),
              Text(err, style: MType.caption.copyWith(color: MA.danger)),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _run, child: const Text('Run')),
      ],
    );
  }
}
