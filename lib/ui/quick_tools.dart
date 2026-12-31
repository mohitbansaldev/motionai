import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/commands/win60_commands.dart';
import '../core/model/layer.dart';
import '../remote/remote_control.dart';
import '../services/quick_preview.dart';
import '../state/editor_controller.dart';
import 'common.dart';
import 'theme.dart';

/// win-60: the one-click tools: glow behind, light round the edge, my look,
/// scene lock and length, source tag, credits, short preview video.
class QuickTools {
  static bool _visual(Layer l) => l.type != LayerType.audio && l.type != LayerType.nullObject && !l.adjustment;
  static bool _has(Layer l, String fx) => l.effects.any((e) => e.type == fx);
  static bool _locked(EditorController c, Layer l) => l.type == LayerType.comp && (c.project.comps[l.compId]?.locked ?? false);

  static void _do(BuildContext context, EditorController c, Map<String, dynamic> cmd, [String? ok]) {
    final e = c.tryRun(cmd);
    if (e != null || ok != null) showSnack(context, e ?? ok!);
  }

  /// Entries for the layer's right-click menu: id, icon, label.
  static List<(String, IconData, String)> menuFor(EditorController c, Layer l) => [
        if (_visual(l)) ('q_glow', Icons.wb_twilight_rounded, _has(l, 'aura') ? 'Take the glow behind off' : 'Glow behind it'),
        if (_visual(l)) ('q_edge', Icons.motion_photos_on_outlined, _has(l, 'edge_light') ? 'Take the running light off' : 'Light running round the edge'),
        if (_visual(l)) ('q_look', Icons.palette_outlined, 'My look on this'),
        if (_visual(l)) ('q_source', Icons.link_rounded, 'Source tag under it…'),
        if (l.type == LayerType.comp || l.type == LayerType.video) ('q_voice', Icons.fit_screen_outlined, 'Make it as long as the voice-over'),
        if (l.type == LayerType.comp || l.type == LayerType.video) ('q_length', Icons.timer_outlined, 'Change its length…'),
        if (l.type == LayerType.comp) ('q_lock', _locked(c, l) ? Icons.lock_open_rounded : Icons.verified_outlined, _locked(c, l) ? 'Unlock this scene' : 'I like this scene: lock it'),
      ];

  static Future<void> run(BuildContext context, EditorController c, Layer l, String id) async {
    switch (id) {
      case 'q_glow':
        _do(context, c, {'op': 'glow_behind', 'layer': l.id, if (_has(l, 'aura')) 'remove': true});
      case 'q_edge':
        _do(context, c, {'op': 'edge_light', 'layer': l.id, if (_has(l, 'edge_light')) 'remove': true});
      case 'q_look':
        _do(context, c, {'op': 'my_look', 'layers': [l.id]});
      case 'q_source':
        final t = await _ask(context, 'Source', 'Where is it from? e.g. The Daily Harbour, 12 May 1961');
        if (t != null && context.mounted) _do(context, c, {'op': 'add_source', 'layer': l.id, 'text': t});
      case 'q_voice':
        try {
          final n = await c.fitToVoice(l.id);
          if (context.mounted) showSnack(context, '"${l.name}" is ${n.toStringAsFixed(1)} s long now, like the voice. Undo brings the old length back.');
        } catch (e) {
          if (context.mounted) showSnack(context, '$e'.replaceFirst('Bad state: ', '').replaceFirst('CommandError: ', ''));
        }
      case 'q_length':
        final t = await _ask(context, 'Length of "${l.name}" in seconds', 'Everything inside gets faster or slower; what comes after moves along', initial: l.duration.toStringAsFixed(1));
        final v = double.tryParse((t ?? '').replaceAll(',', '.'));
        if (v != null && context.mounted) _do(context, c, {'op': 'fit_scene', 'layer': l.id, 'duration': v});
      case 'q_lock':
        final on = _locked(c, l);
        _do(context, c, {'op': on ? 'unlock_scene' : 'lock_scene', 'layer': l.id}, on ? 'Unlocked' : 'Locked: neither you nor Claude can change it by accident.');
    }
  }

  static Future<String?> _ask(BuildContext context, String title, String hint, {String initial = ''}) async {
    final ctl = TextEditingController(text: initial);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(width: 400, child: TextField(controller: ctl, autofocus: true, decoration: InputDecoration(helperText: hint, helperMaxLines: 2), onSubmitted: (s) => Navigator.pop(ctx, s))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: const Text('OK')),
        ],
      ),
    );
    return v == null || v.trim().isEmpty ? null : v.trim();
  }

  // ------------------------------------------------------------- my look

  static Future<File> _lookFile() async => File('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}my_look.json');

  /// The look the user saved, for the button and for Claude's my_look.
  static Future<void> loadLook() async {
    try {
      MyLook.saved = Map<String, dynamic>.from(jsonDecode(await (await _lookFile()).readAsString()) as Map);
    } catch (_) {} // none saved: the standard one
  }

  static Future<void> saveLook(BuildContext context, EditorController c) async {
    final ls = c.selectedLayers;
    if (ls.isEmpty) return showSnack(context, 'Select the background, the main thing or a text that looks right, then save it as your look.');
    final look = MyLook.learn(c.comp, ls, {...MyLook.standard, ...?MyLook.saved});
    MyLook.saved = look;
    try {
      final f = await _lookFile();
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode(look), flush: true);
      if (context.mounted) showSnack(context, 'Saved as your look: ${{for (final l in ls) MyLook.roleOf(c.comp, l)}.whereType<String>().join(', ')}');
    } catch (e) {
      if (context.mounted) showSnack(context, 'Could not keep it: $e');
    }
  }

  static void lookOnScene(BuildContext context, EditorController c) => _do(context, c, {'op': 'my_look', 'scene': true}, 'Your look is on this scene. Undo takes it off.');

  // ------------------------------------------------------------- credits

  static Future<void> credits(BuildContext context, EditorController c) async {
    final list = Win60Commands.credits(c.project);
    final add = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sources and credits'),
        content: SizedBox(
          width: 520,
          height: 320,
          child: list.isEmpty
              ? const Center(child: Text('No sources yet. Right-click a picture → Source tag.\nFootage taken from archives brings its credit along.', textAlign: TextAlign.center))
              : ListView(children: [for (final s in list) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: SelectableText('• $s', style: const TextStyle(fontSize: 13)))]),
        ),
        actions: [
          if (list.isNotEmpty)
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: 'Sources:\n${list.join('\n')}'));
                showSnack(ctx, 'Copied for the video description');
              },
              child: const Text('Copy for the description'),
            ),
          if (list.isNotEmpty) TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add as end credits')),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
    if (add == true && context.mounted) _do(context, c, {'op': 'credits_list', 'add': true, 'in_comp': 'main'}, 'Credits added at the end');
  }

  // ------------------------------------------------------- short preview

  /// Eight seconds from the playhead as a small video, opened when it is ready.
  static Future<void> preview(BuildContext context, EditorController c) async {
    if (c.project.main.layers.isEmpty) return showSnack(context, 'There is nothing to show yet.');
    c.pause();
    final (from, to) = QuickPreview.around(c.inPrecomp ? 0 : c.time, c.project.main.duration);
    final job = RemoteControl.instance.tools.jobs.start('export');
    try {
      await c.save();
      final r = await QuickPreview.settings(job, c.project, from, to);
      if (context.mounted) showSnack(context, 'Making a short video of ${from.toStringAsFixed(0)}–${to.toStringAsFixed(0)} s. You can go on working.');
      await RemoteControl.instance.showExport(c, r);
      while (job.running) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      final file = job.result is Map ? '${(job.result as Map)['file'] ?? ''}' : '';
      if (job.state == 'done' && file.isNotEmpty) {
        await launchUrl(Uri.file(file));
      } else if (context.mounted) {
        showSnack(context, job.error ?? 'The preview was stopped.');
      }
    } catch (e) {
      job.fail(e);
      if (context.mounted) showSnack(context, '$e'.replaceFirst('Bad state: ', ''));
    }
  }
}

/// The buttons at the top of the Edit panel, and the note about a stretched picture.
class QuickToolsBar extends StatelessWidget {
  final EditorController c;
  final Layer layer;
  const QuickToolsBar({super.key, required this.c, required this.layer});

  @override
  Widget build(BuildContext context) {
    final l = layer, soft = c.soft[l.id];
    final items = QuickTools.menuFor(c, l);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (soft != null)
        Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(color: MA.warning.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8), border: Border.all(color: MA.warning.withValues(alpha: 0.5))),
          child: Row(children: [
            const Icon(Icons.warning_amber_rounded, size: 16, color: MA.warning),
            const SizedBox(width: 8),
            Expanded(child: Text('Stretched to ${(soft * 100).round()} % of its real size: it will look soft. Use a larger picture or go in less.', style: const TextStyle(fontSize: 11.5))),
          ]),
        ),
      if (items.isNotEmpty)
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (id, icon, label) in items)
            ActionChip(
              visualDensity: VisualDensity.compact,
              avatar: Icon(icon, size: 15),
              label: Text(label, style: const TextStyle(fontSize: 11.5)),
              onPressed: () => QuickTools.run(context, c, l, id),
            ),
        ]),
    ]);
  }
}
