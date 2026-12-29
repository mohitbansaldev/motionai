import 'package:flutter/material.dart';

import '../core/model/project.dart';
import '../remote/remote_export.dart';
import '../remote/remote_jobs.dart';
import 'export_screen.dart';
import 'theme.dart';

/// win-51: export several projects one after another (over night).
class ExportQueue extends StatefulWidget {
  final List<Project> projects;
  const ExportQueue({super.key, required this.projects});

  static Future<void> open(BuildContext context, List<Project> projects) async {
    final nav = Navigator.of(context);
    final picked = await showDialog<(List<Project>, int)>(context: context, builder: (_) => ExportQueue(projects: projects));
    if (picked == null || picked.$1.isEmpty) return;
    final jobs = RemoteJobs();
    final report = <String>[];
    for (final p in picked.$1) {
      final job = jobs.start('export');
      final safe = p.name.replaceAll(RegExp(r'[^\w\- ]'), '').trim();
      final screen = MaterialPageRoute<void>(
          builder: (_) => ExportScreen(
              project: p, remote: RemoteExport(job: job, shortSide: picked.$2, fileName: '${safe.isEmpty ? 'MotionAI' : safe}_${DateTime.now().millisecondsSinceEpoch}.mp4')));
      nav.push(screen);
      while (job.running) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      report.add('${job.state == 'done' ? '✓' : '✗'} ${p.name}${job.state == 'done' ? '' : ' — ${job.message}'}');
      if (screen.isActive) nav.removeRoute(screen);
      if (job.state == 'cancelled') break; // stopped by hand: the rest stays
    }
    if (!nav.mounted) return;
    await showDialog<void>(
      context: nav.context,
      builder: (ctx) => AlertDialog(
        title: const Text('Export queue finished'),
        content: Text(report.join('\n')),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
  }

  @override
  State<ExportQueue> createState() => _ExportQueueState();
}

class _ExportQueueState extends State<ExportQueue> {
  final _on = <String>[];
  int _res = 1080;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Export several projects'),
        content: SizedBox(
          width: 440,
          height: 380,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('They are exported one after another, in the order you tick them.', style: TextStyle(color: MA.textDim, fontSize: 12.5)),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(children: [
                for (final p in widget.projects)
                  CheckboxListTile(
                    dense: true,
                    value: _on.contains(p.id),
                    title: Text(p.name, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${p.main.duration.toStringAsFixed(1)} s', style: const TextStyle(color: MA.textDim, fontSize: 11)),
                    secondary: _on.contains(p.id) ? Text('${_on.indexOf(p.id) + 1}', style: const TextStyle(color: MA.accentHi, fontWeight: FontWeight.w700)) : null,
                    onChanged: (v) => setState(() => v == true ? _on.add(p.id) : _on.remove(p.id)),
                  ),
              ]),
            ),
            Wrap(spacing: 8, children: [
              for (final r in const [720, 1080, 1440, 2160])
                ChoiceChip(label: Text(r == 2160 ? '4K' : '${r}p'), selected: _res == r, onSelected: (_) => setState(() => _res = r)),
            ]),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: _on.isEmpty
                ? null
                : () => Navigator.pop(context, ([for (final id in _on) widget.projects.firstWhere((p) => p.id == id)], _res)),
            child: Text('Export ${_on.length}'),
          ),
        ],
      );
}
