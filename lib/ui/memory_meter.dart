import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/engine/heavy_layers.dart';
import '../platform/win_gpu_memory.dart';
import '../platform/win_tools.dart';
import '../services/export_process.dart';
import '../state/editor_controller.dart';
import 'theme.dart';

/// win-56: memory in use now, and a warning when the scene at the playhead has
/// a layer that is heavy to draw. In the status bar.
class MemoryMeter extends StatefulWidget {
  final EditorController c;
  const MemoryMeter({super.key, required this.c});

  @override
  State<MemoryMeter> createState() => _MemoryMeterState();
}

class _MemoryMeterState extends State<MemoryMeter> {
  Timer? _timer;
  int _mb = 0;
  int? _gpu;
  int _turn = 0;
  List<(String, double)> _heavy = const [];

  @override
  void initState() {
    super.initState();
    _mb = ProcessInfo.currentRss >> 20;
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _look());
  }

  void _look() {
    if (!mounted) return;
    final c = widget.c;
    if (_turn++ % 8 == 0 && !c.playing) {
      WinGpuMemory.megabytes().then((g) {
        if (mounted && g != _gpu) setState(() => _gpu = g);
      });
    }
    final mb = ProcessInfo.currentRss >> 20;
    final heavy = c.playing ? _heavy : HeavyLayers.at(c.project, c.comp, c.time);
    if ((mb - _mb).abs() < 20 && '$heavy' == '$_heavy') return;
    setState(() {
      _mb = mb;
      _heavy = heavy;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hot = _mb > 4000 || _heavy.isNotEmpty;
    final names = [for (final (n, x) in _heavy.take(5)) '$n: ${x.toStringAsFixed(1)}× the picture'].join('\n');
    return Tooltip(
      message: _heavy.isEmpty
          ? 'Memory MotionAI uses now${_gpu == null ? '' : ', and graphics memory'}'
          : 'Heavy here (effect or mask on a very large layer):\n$names\nTip: precompose it, then put the effect on the comp layer.',
      child: Text('${(_mb / 1024).toStringAsFixed(1)} GB${_gpu == null ? '' : ' · GPU ${(_gpu! / 1024).toStringAsFixed(1)} GB'}${_heavy.isEmpty ? '' : ' · heavy: ${_heavy.length}'}',
          style: TextStyle(fontSize: 11, color: hot ? MA.gold : MA.textDim, fontFeatures: const [FontFeature.tabularFigures()])),
    );
  }
}

/// win-56: the separate export in the status bar: percent, and a tap to stop it.
class ExportChip extends StatelessWidget {
  const ExportChip({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ExportProcess?>(
        valueListenable: ExportProcess.current,
        builder: (context, e, _) {
          if (e == null) return const SizedBox.shrink();
          return ListenableBuilder(
            listenable: e,
            builder: (context, _) {
              final job = e.remote.job;
              if (!job.running && DateTime.now().difference(job.finished ?? job.started).inMinutes > 10) return const SizedBox.shrink();
              final text = switch (job.state) {
                'running' => 'Export ${e.percent} %',
                'done' => 'Export ready',
                'failed' => 'Export failed',
                _ => 'Export cancelled',
              };
              return Padding(
                padding: const EdgeInsets.only(right: 14),
                child: InkWell(
                  onTap: () => _tap(context, e),
                  child: Tooltip(
                    message: '${e.name}${job.message.isEmpty ? '' : '\n${job.message}'}',
                    child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: job.state == 'failed' ? Colors.redAccent : MA.accentHi)),
                  ),
                ),
              );
            },
          );
        },
      );

  Future<void> _tap(BuildContext context, ExportProcess e) async {
    final job = e.remote.job;
    if (!job.running) {
      final file = job.result is Map ? '${(job.result as Map)['file'] ?? ''}' : '';
      if (file.isNotEmpty) await WinTools.showInFolder(file);
      return;
    }
    final stop = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Export ${e.percent} %'),
        content: const Text('Stop this export? The finished part is kept.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep going')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Stop')),
        ],
      ),
    );
    if (stop == true) e.cancel();
  }
}
