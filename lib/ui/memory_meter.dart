import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/engine/heavy_layers.dart';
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
          ? 'Memory MotionAI uses now'
          : 'Heavy here (effect or mask on a very large layer):\n$names\nTip: precompose it, then put the effect on the comp layer.',
      child: Text('${(_mb / 1024).toStringAsFixed(1)} GB${_heavy.isEmpty ? '' : ' · heavy: ${_heavy.length}'}',
          style: TextStyle(fontSize: 11, color: hot ? MA.gold : MA.textDim, fontFeatures: const [FontFeature.tabularFigures()])),
    );
  }
}
