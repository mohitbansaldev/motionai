import 'package:flutter/material.dart';

import '../../state/editor_controller.dart';
import '../../state/marker_nav.dart';
import '../timeline/scrub_bar.dart';
import '../theme.dart';

/// win-58: play, marker buttons, time and a scrub bar laid over the picture:
/// on the player in the editor and in full screen.
class PlayerBar extends StatelessWidget {
  final EditorController c;
  final bool big;
  final Widget? trailing;
  const PlayerBar({super.key, required this.c, this.big = false, this.trailing});

  Widget _btn(IconData icon, String tip, VoidCallback onTap, {double? size}) => IconButton(
        tooltip: tip,
        iconSize: size ?? (big ? 24 : 18),
        padding: EdgeInsets.zero,
        constraints: BoxConstraints.tightFor(width: big ? 40 : 28, height: big ? 40 : 28),
        icon: Icon(icon, color: Colors.white),
        onPressed: onTap,
      );

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {}, // a press beside a button does not start the video or pick a layer
        child: Container(
          padding: EdgeInsets.fromLTRB(big ? 16 : 4, big ? 26 : 12, big ? 16 : 6, big ? 12 : 3),
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xD9000000)]),
          ),
          child: ListenableBuilder(
            listenable: Listenable.merge([c, c.timeNotifier]),
            builder: (context, _) {
              final marks = c.compMarkers.isNotEmpty;
              final now = c.markerAt(c.time)?.label ?? '';
              return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                if (marks) _btn(Icons.skip_previous_rounded, 'Previous marker (Page Up)', () => c.jumpMarker(-1)),
                _btn(c.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, 'Play / pause (Space)', c.togglePlay, size: big ? 32 : 24),
                if (marks) _btn(Icons.skip_next_rounded, 'Next marker (Page Down)', () => c.jumpMarker(1)),
                const SizedBox(width: 4),
                Expanded(child: ScrubBar(c: c, height: big ? 34 : 28)),
                const SizedBox(width: 4),
                Text(
                  '${shortTime(c.time)} / ${shortTime(c.comp.duration)}${big && now.isNotEmpty ? '   $now' : ''}',
                  style: TextStyle(
                      fontFamily: MA.fontFamily, color: Colors.white, fontSize: big ? 14 : 11, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
                ?trailing,
              ]);
            },
          ),
        ),
      );
}

/// The player's bar in the editor: there while the mouse is over the picture.
class HoverPlayerBar extends StatefulWidget {
  final EditorController c;
  final Widget child;
  const HoverPlayerBar({super.key, required this.c, required this.child});

  @override
  State<HoverPlayerBar> createState() => _HoverPlayerBarState();
}

class _HoverPlayerBarState extends State<HoverPlayerBar> {
  bool _in = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _in = true),
        onExit: (_) => setState(() => _in = false),
        child: Stack(fit: StackFit.expand, children: [
          widget.child,
          Positioned(
            left: 0,
            right: 76, // the preview quality switch
            bottom: 0,
            child: IgnorePointer(
              ignoring: !_in,
              child: AnimatedOpacity(opacity: _in ? 1 : 0, duration: const Duration(milliseconds: 140), child: PlayerBar(c: widget.c)),
            ),
          ),
        ]),
      );
}
