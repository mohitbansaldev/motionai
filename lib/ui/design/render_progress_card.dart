import 'package:flutter/material.dart';

import '../theme.dart';
import 'tokens.dart';

/// v4-ui: render progress for the export screen: a gold progress bar, the
/// percentage, and elapsed / time left / speed / frames.
///
/// Pure display: the export screen passes what it already knows (frame
/// counter and its stopwatch). Time left = elapsed / done - elapsed, shown
/// once 2 % is done (before that the estimate jumps around).
class RenderProgressCard extends StatelessWidget {
  /// Frames rendered so far (1-based: the frame being rendered).
  final int frame;
  final int frames;
  final Duration elapsed;

  /// Frames are done; audio is being mixed and the file saved.
  final bool finishing;

  /// One line under the title, e.g. "1920 × 1080 · 30 fps".
  final String? detail;
  final VoidCallback? onCancel;

  const RenderProgressCard({
    super.key,
    required this.frame,
    required this.frames,
    required this.elapsed,
    this.finishing = false,
    this.detail,
    this.onCancel,
  });

  /// 0..1.
  double get fraction {
    if (finishing) return 1;
    if (frames <= 0) return 0;
    return (frame / frames).clamp(0.0, 1.0).toDouble();
  }

  double get _elapsedSeconds => elapsed.inMilliseconds / 1000;

  /// Seconds left, or null while there is too little data.
  double? get secondsLeft {
    if (finishing) return null;
    final f = fraction;
    final e = _elapsedSeconds;
    if (f <= 0.02 || e <= 0) return null;
    final left = e / f - e;
    return left < 0 ? 0.0 : left;
  }

  /// Rendered frames per second so far, or null.
  double? get speed {
    final e = _elapsedSeconds;
    if (e <= 0.5 || frame <= 0) return null;
    return frame / e;
  }

  Widget _stat(String label, String value, {bool strong = false}) => Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.toUpperCase(), style: MType.overline),
          const SizedBox(height: 3),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: strong ? MType.timecode : MType.timecode.copyWith(color: MA.text)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final f = fraction;
    final left = secondsLeft;
    final sp = speed;
    final d = detail;
    final cancel = onCancel;
    return Container(
      padding: const EdgeInsets.all(MSpace.lg),
      decoration: MA.panel(radius: MRadius.lg),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(finishing ? 'Mixing audio and saving…' : 'Rendering', style: MType.heading),
              if (d != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(d, maxLines: 1, overflow: TextOverflow.ellipsis, style: MType.caption)),
            ]),
          ),
          Text('${(f * 100).floor()} %', style: MType.timecode.copyWith(fontSize: 20)),
        ]),
        const SizedBox(height: MSpace.md),
        ClipRRect(
          borderRadius: BorderRadius.circular(MRadius.pill),
          child: SizedBox(
            height: 6,
            child: finishing
                ? const LinearProgressIndicator(minHeight: 6)
                : Stack(fit: StackFit.expand, children: [
                    const ColoredBox(color: MA.surface3),
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: f,
                      child: const DecoratedBox(decoration: BoxDecoration(gradient: MA.gradient)),
                    ),
                  ]),
          ),
        ),
        const SizedBox(height: MSpace.md),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _stat('Time left', finishing ? 'almost done' : (left == null ? 'estimating…' : mFormatDuration(left)), strong: true),
          _stat('Elapsed', mFormatDuration(_elapsedSeconds)),
          _stat('Speed', sp == null ? '–' : '${sp.toStringAsFixed(1)} fps'),
          _stat('Frames', finishing ? '$frames / $frames' : '$frame / $frames'),
        ]),
        const SizedBox(height: MSpace.md),
        Row(children: [
          const Icon(Icons.info_outline_rounded, size: 14, color: MA.textFaint),
          const SizedBox(width: 6),
          const Expanded(child: Text('Keep the app open while exporting.', style: MType.caption)),
          // No keyboard focus: a stray Enter / Space must not cancel an export (win-30).
          if (cancel != null) ExcludeFocus(child: TextButton(onPressed: cancel, child: const Text('Cancel'))),
        ]),
      ]),
    );
  }
}
