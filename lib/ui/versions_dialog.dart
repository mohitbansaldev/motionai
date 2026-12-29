import 'dart:io';

import 'package:flutter/material.dart';

import '../services/project_storage.dart';
import '../state/editor_controller.dart';
import 'theme.dart';

/// win-51: kept copies of the project. One is made by itself before Claude
/// edits (at most every 10 minutes); going back is one undo step.
class VersionsDialog extends StatefulWidget {
  final EditorController c;
  const VersionsDialog({super.key, required this.c});

  static Future<void> open(BuildContext context, EditorController c) => showDialog(context: context, builder: (_) => VersionsDialog(c: c));

  @override
  State<VersionsDialog> createState() => _VersionsDialogState();
}

class _VersionsDialogState extends State<VersionsDialog> {
  List<ProjectVersion>? _all;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final v = await widget.c.storage.versions(widget.c.project);
    if (mounted) setState(() => _all = v);
  }

  Future<void> _keep() async {
    setState(() => _busy = true);
    await widget.c.storage.saveVersion(widget.c.project, 'my version');
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _back(ProjectVersion v) async {
    final json = await File(v.path).readAsString();
    widget.c.restoreVersion(json);
    if (mounted) Navigator.pop(context);
  }

  static String _when(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    final now = DateTime.now();
    final today = t.year == now.year && t.month == now.month && t.day == now.day;
    return '${today ? 'Today' : '${two(t.day)}/${two(t.month)}'}  ${two(t.hour)}:${two(t.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    return AlertDialog(
      title: const Text('Versions'),
      content: SizedBox(
        width: 420,
        height: 340,
        child: all == null
            ? const Center(child: CircularProgressIndicator())
            : all.isEmpty
                ? const Center(child: Text('No versions yet. One is kept before Claude edits.', style: TextStyle(color: MA.textDim)))
                : ListView(children: [
                    for (final v in all)
                      ListTile(
                        dense: true,
                        leading: Icon(v.label == 'before Claude' ? Icons.smart_toy_outlined : Icons.bookmark_outline_rounded, size: 18, color: MA.accent),
                        title: Text(_when(v.at)),
                        subtitle: Text(v.label, style: const TextStyle(color: MA.textDim, fontSize: 11.5)),
                        trailing: TextButton(onPressed: () => _back(v), child: const Text('Go back to this')),
                      ),
                  ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : _keep, child: const Text('Keep this state')),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}
