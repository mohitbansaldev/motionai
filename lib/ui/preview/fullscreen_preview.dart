import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../platform/win_window.dart'; // win-51
import '../../state/editor_controller.dart';
import '../../state/marker_nav.dart'; // win-58
import '../../core/engine/evaluator.dart';
import 'composition_canvas.dart';
import 'player_bar.dart'; // win-58
import 'preview_quality.dart';

/// win-46: full-screen preview. Space / click = play-pause, Esc / F = close,
/// ←/→ = one frame (Shift = one second), Page Up/Down = markers. win-58: the
/// scrub bar comes with the mouse and goes after two seconds of playing.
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
  Timer? _away;

  void _show() {
    _away?.cancel();
    _away = Timer(const Duration(seconds: 2), () {
      if (mounted && widget.c.playing) setState(() => _hud = false);
    });
    if (!_hud) setState(() => _hud = true);
  }

  @override
  void initState() {
    super.initState();
    WinWindow.fullscreenSoon(true); // win-51: the whole monitor; win-56: after the page has opened
  }

  @override
  void dispose() {
    WinWindow.fullscreenSoon(false, after: Duration.zero);
    _away?.cancel();
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final c = widget.c;
    final k = e.logicalKey;
    final arrow = k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.arrowLeft;
    if (e is KeyRepeatEvent && !arrow) return KeyEventResult.handled;
    final step = HardwareKeyboard.instance.isShiftPressed ? 1.0 : 1 / c.comp.fps;
    if (k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.keyF) {
      Navigator.of(context).maybePop();
    } else if (k == LogicalKeyboardKey.space) {
      c.togglePlay();
    } else if (k == LogicalKeyboardKey.arrowRight) {
      c.seek(c.time + step);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      c.seek(c.time - step);
    } else if (k == LogicalKeyboardKey.pageDown) {
      c.jumpMarker(1);
    } else if (k == LogicalKeyboardKey.pageUp) {
      c.jumpMarker(-1);
    } else if (k == LogicalKeyboardKey.home) {
      c.seek(0);
    } else if (k == LogicalKeyboardKey.end) {
      c.seek(c.comp.duration);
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
          cursor: _hud ? MouseCursor.defer : SystemMouseCursors.none,
          onHover: (_) => _show(),
          child: Stack(fit: StackFit.expand, children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  c.togglePlay();
                  _show();
                },
                onDoubleTap: () => Navigator.of(context).maybePop(),
                child: Center(child: AspectRatio(aspectRatio: c.comp.width / c.comp.height, child: _picture(c))),
              ),
              ListenableBuilder(
                listenable: c,
                builder: (_, _) => Align(
                  alignment: Alignment.bottomCenter,
                  child: IgnorePointer(
                    ignoring: !_hud && c.playing,
                    child: AnimatedOpacity(
                      opacity: _hud || !c.playing ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: PlayerBar(
                        c: c,
                        big: true,
                        trailing: IconButton(
                          tooltip: 'Exit full screen (Esc)',
                          icon: const Icon(Icons.fullscreen_exit, color: Colors.white),
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
        ),
      ),
    );
  }
}
