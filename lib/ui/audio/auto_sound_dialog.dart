import 'package:flutter/material.dart';

import '../../audio/auto_sound_design.dart';
import '../../audio/sfx_library.dart';
import '../../core/commands/edit_commands.dart';
import '../../state/editor_controller.dart';
import '../common.dart';
import '../theme.dart';

/// win-56: sound for the open scene with one button. It shows what it will
/// add before it adds it; running it again replaces its own earlier sounds,
/// never the ones placed by hand.
class AutoSoundDialog extends StatefulWidget {
  final EditorController c;
  const AutoSoundDialog({super.key, required this.c});

  static Future<void> open(BuildContext context, EditorController c) async {
    SfxLibrary.dir ??= await c.storage.mediaDir();
    if (!context.mounted) return;
    await showDialog<void>(context: context, builder: (_) => AutoSoundDialog(c: c));
  }

  /// The lines "2.40 s  whoosh  …" of what would be added.
  static (List<String>, String?) plan(EditorController c, String intensity, bool ambience) {
    try {
      final r = EditCommands.runAtomic(c.project, command(intensity, ambience, dry: true), now: c.time);
      return ([for (final l in r.log) if (RegExp(r'^\d+\.\d+ s ').hasMatch(l)) l], null);
    } on CommandError catch (e) {
      return (const [], e.message);
    }
  }

  static Map<String, dynamic> command(String intensity, bool ambience, {bool dry = false}) =>
      {'op': 'auto_sound_design', 'intensity': intensity, 'replace': true, if (!ambience) 'ambience': false, if (dry) 'dry_run': true};

  @override
  State<AutoSoundDialog> createState() => _AutoSoundDialogState();
}

class _AutoSoundDialogState extends State<AutoSoundDialog> {
  String _intensity = 'normal';
  bool _ambience = true, _mix = true;
  late (List<String>, String?) _plan = AutoSoundDialog.plan(widget.c, _intensity, _ambience);

  void _again() => _plan = AutoSoundDialog.plan(widget.c, _intensity, _ambience);

  void _apply() {
    final e = widget.c.tryRun({
      'op': 'batch',
      'commands': [
        AutoSoundDialog.command(_intensity, _ambience),
        if (_mix) {'op': 'auto_mix'},
      ],
    });
    if (e != null) {
      setState(() => _plan = (_plan.$1, e));
      return;
    }
    final n = _plan.$1.length;
    Navigator.pop(context);
    showSnack(context, '$n sounds added. Ctrl+Z takes them out again.');
  }

  @override
  Widget build(BuildContext context) {
    final (lines, error) = _plan;
    return AlertDialog(
      title: const Text('Auto sound'),
      content: SizedBox(
        width: 560,
        height: 420,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Listens to the movement in this scene: what flies in, hits, turns or cuts gets a sound.', style: TextStyle(fontSize: 12.5, color: MA.textDim)),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: [
              for (final i in AutoSoundDesign.intensities) ButtonSegment(value: i, label: Text(const {'subtle': 'Few', 'normal': 'Normal', 'rich': 'Many'}[i] ?? i)),
            ],
            selected: {_intensity},
            onSelectionChanged: (v) => setState(() {
              _intensity = v.first;
              _again();
            }),
          ),
          Row(children: [
            Expanded(
              child: CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Quiet room sound underneath'),
                value: _ambience,
                onChanged: (v) => setState(() {
                  _ambience = v ?? true;
                  _again();
                }),
              ),
            ),
            Expanded(
              child: CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Balance voice, music and effects'),
                value: _mix,
                onChanged: (v) => setState(() => _mix = v ?? true),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text(error ?? (lines.isEmpty ? 'No movement found that needs a sound.' : '${lines.length} sounds:'),
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: error == null ? MA.text : MA.danger)),
          const SizedBox(height: 4),
          Expanded(
            child: Container(
              decoration: BoxDecoration(color: MA.surface2, borderRadius: BorderRadius.circular(8)),
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: lines.length,
                itemBuilder: (_, i) => InkWell(
                  onTap: () => widget.c.seek(double.tryParse(lines[i].split(' ').first) ?? widget.c.time),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    child: Text(lines[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton.icon(icon: const Icon(Icons.graphic_eq_rounded, size: 18), label: const Text('Add the sound'), onPressed: lines.isEmpty ? null : _apply),
      ],
    );
  }
}
