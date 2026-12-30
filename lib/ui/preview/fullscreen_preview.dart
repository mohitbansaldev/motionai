import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../platform/win_window.dart'; // win-51
import '../../state/editor_controller.dart';
import '../../core/engine/evaluator.dart';
import 'composition_canvas.dart';
import 'preview_quality.dart';

/// win-46: full-screen preview. Space / click = play-pause, Esc / F = close,
/// ←/→ = one frame.
class FullscreenPreview extends StatefulWidget {
  final EditorController c;
  const FullscreenPreview({super.key, required this.c});

  static void open(BuildContext context, EditorController c) {
    Navigator.of(context).push(PageRouteBuilder(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (_, __, ___) => FullscreenPreview(c: c),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  State<FullscreenPreview> createState() => _FullscreenPreviewState();
}

class _FullscreenPreviewState extends State<FullscreenPreview> {
  final _focus = FocusNode();
  bool _hud = true;

  @override
  void initState() {
    super.initState();
    WinWindow.fullscreenSoon(true); // win-51: the whole monitor; win-56: after the page has opened
  }

  @override
  void dispose() {
    WinWindow.fullscreenSoon(false, after: Duration.zero);
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final c = widget.c;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.keyF) {
      Navigator.of(context).maybePop();
    } else if (k == LogicalKeyboardKey.space) {
      c.togglePlay();
    } else if (k == LogicalKeyboardKey.arrowRight) {
      c.seek(c.time + 1 / c.comp.fps);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      c.seek(c.time - 1 / c.comp.fps);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// win-52: just the picture. The editor's own preview stays alive under this
  /// page; showing that same widget here a second time (it has a global key)
  /// broke the widget tree: a black screen.
  Widget _picture(EditorController c) => LayoutBuilder(builder: (context, box) {
        final scale = box.maxWidth / c.comp.width;
        return AnimatedBuilder(
          animation: Listenable.merge([c, c.timeNotifier, c.videos, PreviewQuality.instance]),
          builder: (context, _) => FittedBox(
            fit: BoxFit.contain,
            child: CompositionCanvas(
              comp: c.comp,
              project: c.project,
              time: c.time,
              videos: c.videos,
              items: Evaluator.evaluate(c.comp, c.time, velocity: !c.playing),
              draft: true,
              playing: c.playing,
              previewScale: scale * (MediaQuery.maybeDevicePixelRatioOf(context) ?? 1) * PreviewQuality.instance.factor(playing: c.playing),
            ),
          ),
        );
      });

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _key,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: MouseRegion(
          onHover: (_) { if (!_hud) setState(() => _hud = true); },
          child: GestureDetector(
            onTap: c.togglePlay,
            onDoubleTap: () => Navigator.of(context).maybePop(),
            child: Stack(fit: StackFit.expand, children: [
              Center(child: AspectRatio(aspectRatio: c.comp.width / c.comp.height, child: _picture(c))),
              AnimatedBuilder(
                animation: Listenable.merge([c, c.timeNotifier]),
                builder: (_, __) => AnimatedOpacity(
                  opacity: _hud && !c.playing ? 1 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          icon: Icon(c.playing ? Icons.pause : Icons.play_arrow, color: Colors.white),
                          onPressed: c.togglePlay,
                        ),
                        Text('${c.time.toStringAsFixed(2)} / ${c.comp.duration.toStringAsFixed(2)} s',
                            style: const TextStyle(color: Colors.white70)),
                        const SizedBox(width: 12),
                        IconButton(
                          tooltip: 'Exit full screen (Esc)',
                          icon: const Icon(Icons.fullscreen_exit, color: Colors.white),
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
