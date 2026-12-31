import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/engine/precomp.dart'; // win-51
import '../../core/engine/track_layout.dart'; // win-51
import '../../core/model/layer.dart';
import '../../core/model/project.dart' show Ids; // BULK (Agent N)
import '../../state/editor_controller.dart';
import '../../state/marker_nav.dart'; // win-58
import '../common.dart';
import 'graph_pane.dart'; // win-56
import 'timeline_media.dart'; // win-51
import '../design/tokens.dart'; // v4-ui
import '../theme.dart'; // v4-ui

const double _headerW = 132;
const double _rulerH = 28;
const double _layerRowH = 34, _videoRowH = 46, _audioRowH = 38, _cameraRowH = 26;
const double _handleW = 16;

enum _Drag { none, scrub, scroll, move, trimIn, trimOut, zoom, marquee } // BULK (Agent N): marquee

/// Layer timeline: ruler + playhead, one row per layer (plus a camera row),
/// drag clips to move, drag edges to trim, pinch to zoom, long-press a row
/// for the layer menu. With a mouse: hover highlights, right-click menu,
/// wheel scrolls (Shift = sideways, Ctrl/Alt = zoom at the pointer).
class TimelineView extends StatefulWidget {
  final EditorController controller;
  final void Function(Layer layer) onLayerMenu;

  /// Right-click on a clip/row (desktop). Falls back to [onLayerMenu].
  final void Function(Layer layer, Offset globalPosition)? onLayerContextMenu;
  const TimelineView({super.key, required this.controller, required this.onLayerMenu, this.onLayerContextMenu});

  @override
  State<TimelineView> createState() => TimelineViewState();
}

class _Viewport {
  double pxPerSec = 80;
  double scrollX = 0; // seconds offset * pxPerSec
  double scrollY = 0;
  int hoverRow = -2; // -2 = none
  bool hoverClip = false;
  Rect? marquee; // BULK (Agent N): rubber-band rectangle (local px)

  // win-51 >>> rows: tracks (several clips each) or one layer per row
  List<TimelineTrack> rows = const [];
  List<double> tops = const [0, _cameraRowH]; // content y of row r (0 = camera); last = total height
  Object? sig;
  int hidden = 0; // layers left out because they are switched off
  Layer? hoverLayer;
  bool freeze = false; // a drag is running: keep every clip on its row
  int dropRow = -1; // row a dragged clip would land on
  final scrolled = ValueNotifier<int>(0);

  double get contentH => tops.last;

  static double heightOf(TimelineTrack t) => t.kind == 'video' ? _videoRowH : (t.kind == 'layer' ? _layerRowH : _audioRowH);

  /// Rebuilds the rows when the project, the open comp or the view changed.
  void layout(EditorController c, {bool force = false}) {
    final o = TimelineOptions.instance;
    final now = Object.hash(identityHashCode(c.comp), Precomp.revision, c.comp.layers.length, o.tracks, o.hidden, o.kept.length);
    if (freeze && !force) {
      _refresh(c);
      return;
    }
    if (now == sig && !force) return;
    sig = now;
    hidden = 0;
    if (o.tracks) {
      final show = <Layer>[];
      for (final l in c.comp.layers) {
        if (l.visible || o.hidden || o.kept.contains(l.id) || c.isSelected(l.id)) {
          show.add(l);
        } else {
          hidden++;
        }
      }
      rows = TrackLayout.tracks(c.project, show);
    } else {
      rows = [for (final l in c.comp.layers) TimelineTrack(l.name, 'layer', 0, [l])];
    }
    final t = <double>[0, _cameraRowH];
    for (int i = 0; i < rows.length; i++) {
      final gap = i > 0 && rows[i].isAudio && !rows[i - 1].isAudio ? 8.0 : 0.0; // picture | sound
      if (gap > 0) t[t.length - 1] += gap;
      t.add(t.last + heightOf(rows[i]));
    }
    tops = t;
  }

  /// Same rows, current layer objects (an edit may replace them).
  void _refresh(EditorController c) {
    rows = [
      for (final t in rows) TimelineTrack(t.label, t.kind, t.lane, [for (final l in t.layers) c.comp.layerById(l.id) ?? l]),
    ];
  }
  // <<< win-51
}

/// Public so the desktop editor can zoom from buttons and shortcuts.
class TimelineViewState extends State<TimelineView> {
  final _vp = _Viewport();
  _Drag _drag = _Drag.none;
  Layer? _dragLayer;
  double _dragStartX = 0;
  double _origStart = 0, _origEnd = 0;
  double _zoomBase = 80;
  Size _size = Size.zero;

  // BULK (Agent N) >>> multi-selection drag state
  PointerDeviceKind _pointerKind = PointerDeviceKind.touch;
  final Map<String, (double, double)> _origTimes = {}; // id → (start, end) at drag start
  List<String> _marqueeBase = const [];
  Offset _marqueeFrom = Offset.zero;
  bool get _mouse => _pointerKind == PointerDeviceKind.mouse || _pointerKind == PointerDeviceKind.trackpad;
  bool get _ctrl => HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
  bool get _shift => HardwareKeyboard.instance.isShiftPressed;

  /// Layers whose clip touches the rubber band [r].
  List<String> _inMarquee(Rect r) {
    final out = <String>[];
    for (int i = 0; i < _vp.rows.length; i++) {
      final top = _rulerH + _vp.tops[i + 1] - _vp.scrollY, h = _Viewport.heightOf(_vp.rows[i]);
      for (final l in _vp.rows[i].layers) {
        if (Rect.fromLTRB(_xAtTime(l.start), top + 3, _xAtTime(l.end), top + h - 3).overlaps(r)) out.add(l.id);
      }
    }
    return out;
  }

  /// The layers a drag on [l] moves / trims: the whole selection when [l] is part of it.
  List<Layer> _dragSet(Layer l) {
    if (!c.hasMultiSelection || !c.isSelected(l.id)) return [l];
    return [for (final o in c.selectedLayers) if (!o.locked) o];
  }
  // <<< BULK (Agent N)

  EditorController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.timeNotifier.addListener(_follow);
    TimelineOptions.instance.addListener(_options);
  }

  void _options() {
    if (mounted) setState(_clampScroll);
  }

  @override
  void dispose() {
    c.timeNotifier.removeListener(_follow);
    TimelineOptions.instance.removeListener(_options);
    zoomLevel.dispose();
    viewChanged.dispose();
    super.dispose();
  }

  /// Keeps the playhead in view during playback.
  void _follow() {
    if (!c.playing || _size.width == 0) return;
    final x = c.time * _vp.pxPerSec - _vp.scrollX;
    final w = _size.width - _headerW;
    if (x > w * 0.85 || x < 0) {
      _vp.scrollX = math.max(0.0, c.time * _vp.pxPerSec - w * 0.15);
      _vp.scrolled.value++;
      _afterFrame();
    }
  }

  double get pxPerSec => _vp.pxPerSec;

  // win-58 >>> for the scrub bar above the timeline
  /// Fires when the timeline scrolls or zooms.
  final viewChanged = ValueNotifier<int>(0);

  /// First and last second in view.
  (double, double)? get visibleRange => _size.width <= _headerW
      ? null
      : (_vp.scrollX / _vp.pxPerSec, math.min(c.comp.duration, (_vp.scrollX + _size.width - _headerW) / _vp.pxPerSec));

  /// Scrolls so [t] is in view.
  void reveal(double t) {
    final w = _size.width - _headerW, x = t * _vp.pxPerSec - _vp.scrollX;
    if (w <= 0 || (x >= 12 && x <= w - 12)) return;
    _vp.scrollX = t * _vp.pxPerSec - (x < 12 ? w * 0.2 : w * 0.8);
    _clampScroll();
    setState(() {});
  }

  /// The marker flag under [p] on the ruler (its triangle or name).
  double? _markerAt(Offset p) {
    double? hit;
    for (final m in c.compMarkers) {
      final mx = _xAtTime(m.time);
      if (p.dx >= mx - 6 && p.dx <= mx + (m.label.isEmpty || p.dy < _rulerH - 14 ? 6 : 8 + m.label.length * 6.0)) hit = m.time;
    }
    return hit;
  }

  void _afterFrame() {
    final now = Object.hash(_vp.scrollX, _vp.pxPerSec, _size.width).hashCode;
    if (now == viewChanged.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) viewChanged.value = now;
    });
  }
  // <<< win-58

  // win-52 >>> zoom as 0..1 for the slider (each step feels the same)
  static const _maxZoom = 800.0;

  /// win-60: the furthest zoom out. A long video goes below 8 px a second, so
  /// that the whole of it fits in the window (it stopped at 8: 14 minutes were
  /// 6500 px wide).
  double get _minZoom => math.min(8.0, _fitZoom);
  double get _fitZoom {
    if (_size.width == 0) return 8.0;
    return math.max(60.0, _size.width - _headerW - 40) / math.max(0.5, c.comp.duration);
  }

  final zoomLevel = ValueNotifier<double>(math.log(80 / 8) / math.log(_maxZoom / 8));

  void setZoomLevel(double v) => zoomBy(_minZoom * math.pow(_maxZoom / _minZoom, v.clamp(0.0, 1.0)) / _vp.pxPerSec);

  void _zoomChanged() {
    final v = (math.log(_vp.pxPerSec / _minZoom) / math.log(_maxZoom / _minZoom)).clamp(0.0, 1.0).toDouble();
    if ((v - zoomLevel.value).abs() > 1e-6) zoomLevel.value = v;
  }
  // <<< win-52

  /// Zooms by [factor] keeping the time under [focusX] (default: playhead) still.
  void zoomBy(double factor, {double? focusX}) {
    if (_size.width == 0) return;
    final fx = focusX ?? _xAtTime(c.time).clamp(_headerW, _size.width).toDouble();
    final focusT = _timeAtX(fx);
    _vp.pxPerSec = (_vp.pxPerSec * factor).clamp(_minZoom, _maxZoom).toDouble();
    _vp.scrollX = focusT * _vp.pxPerSec - (fx - _headerW);
    _clampScroll();
    _zoomChanged();
    setState(() {});
  }

  /// Shows the whole composition.
  void zoomToFit() {
    if (_size.width == 0) return;
    _vp.pxPerSec = math.min(_fitZoom, _maxZoom);
    _vp.scrollX = 0;
    _clampScroll();
    _zoomChanged();
    setState(() {});
  }

  void _onPointerSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (ev) {
      final s = ev as PointerScrollEvent;
      final kb = HardwareKeyboard.instance;
      final dy = s.scrollDelta.dy, dx = s.scrollDelta.dx;
      if (kb.isControlPressed || kb.isAltPressed) {
        zoomBy(math.exp(-dy / 300), focusX: math.max(_headerW, s.localPosition.dx));
        return;
      }
      final overflowY = _vp.contentH > _size.height - _rulerH;
      if (kb.isShiftPressed || !overflowY || s.localPosition.dy < _rulerH) {
        _vp.scrollX += dy + dx;
      } else {
        _vp.scrollY += dy;
        _vp.scrollX += dx;
      }
      _clampScroll();
      setState(() {});
    });
  }

  void _onHover(PointerHoverEvent e) {
    final p = e.localPosition;
    final row = _rowAt(p.dy);
    final l = _layerAt(p);
    final onClip = l != null && p.dx > _headerW;
    if (row != _vp.hoverRow || onClip != _vp.hoverClip || l != _vp.hoverLayer) {
      setState(() {
        _vp.hoverRow = row;
        _vp.hoverClip = onClip;
        _vp.hoverLayer = onClip ? l : null;
      });
    }
    final cursor = _cursorAt(p);
    if (cursor != _cursor) setState(() => _cursor = cursor);
  }

  MouseCursor _cursor = SystemMouseCursors.basic;

  MouseCursor _cursorAt(Offset p) {
    if (p.dx <= _headerW) return SystemMouseCursors.click;
    final row = _rowAt(p.dy);
    if (row == -1) return _markerAt(p) != null ? SystemMouseCursors.click : SystemMouseCursors.resizeColumn;
    final l = _layerAt(p, slop: _handleW * 0.6);
    if (l == null || l.locked) return SystemMouseCursors.basic;
    final x0 = _xAtTime(l.start), x1 = _xAtTime(l.end);
    if (c.isSelected(l.id) && ((p.dx - x0).abs() < _handleW * 0.6 || (p.dx - x1).abs() < _handleW * 0.6)) {
      return SystemMouseCursors.resizeLeftRight;
    }
    if (p.dx >= x0 && p.dx <= x1) return SystemMouseCursors.grab;
    return SystemMouseCursors.basic;
  }

  void _onSecondaryTap(TapUpDetails d) {
    final row = _rowAt(d.localPosition.dy);
    if (row == 0) {
      c.selectCamera();
      return;
    }
    final l = _layerAt(d.localPosition);
    if (l == null) return;
    if (!c.isSelected(l.id)) c.select(l.id); // BULK (Agent N): keep a multi-selection for its menu
    final cb = widget.onLayerContextMenu;
    if (cb != null) {
      cb(l, d.globalPosition);
    } else {
      widget.onLayerMenu(l);
    }
  }

  double _timeAtX(double x) => (x - _headerW + _vp.scrollX) / _vp.pxPerSec;
  double _xAtTime(double t) => _headerW + t * _vp.pxPerSec - _vp.scrollX;

  /// Row -1 = ruler, 0 = camera, 1.. = [_Viewport.rows] (past the end: rows.length + 1).
  int _rowAt(double y) {
    if (y < _rulerH) return -1;
    final v = y - _rulerH + _vp.scrollY;
    final t = _vp.tops;
    for (int r = 0; r < t.length - 1; r++) {
      if (v < t[r + 1]) return r;
    }
    return t.length - 1;
  }

  /// The clip under [p] (the top one where clips touch); in the header the
  /// row's only layer. [slop]: extra px around the clip ends.
  Layer? _layerAt(Offset p, {double slop = 0}) {
    final i = _rowAt(p.dy) - 1;
    if (i < 0 || i >= _vp.rows.length) return null;
    final row = _vp.rows[i];
    if (row.kind == 'layer' && (p.dx <= _headerW || slop == 0)) return row.layers.first;
    if (p.dx <= _headerW) return null;
    Layer? near;
    for (final l in row.layers) {
      final x0 = _xAtTime(l.start), x1 = _xAtTime(l.end);
      if (p.dx >= x0 && p.dx <= x1) return l;
      if (slop > 0 && p.dx >= x0 - slop && p.dx <= x1 + slop && (near == null || c.isSelected(l.id))) near = l;
    }
    return near;
  }

  void _clampScroll() {
    _vp.layout(c);
    // Zoomed all the way out nothing is left to scroll to.
    final contentW = c.comp.duration * _vp.pxPerSec + (_vp.pxPerSec <= _fitZoom + 1e-6 ? 0 : 120);
    final viewW = math.max(1.0, _size.width - _headerW);
    _vp.scrollX = _vp.scrollX.clamp(0.0, math.max(0.0, contentW - viewW));
    final viewH = math.max(1.0, _size.height - _rulerH);
    _vp.scrollY = _vp.scrollY.clamp(0.0, math.max(0.0, _vp.contentH + 24 - viewH));
  }

  /// Track header: the eye / speaker switches the whole track, the name selects it.
  void _onTrackHeader(TimelineTrack t, double x) {
    if (x > _headerW - 30) {
      final on = !t.layers.any((l) => l.visible);
      if (!on) TimelineOptions.instance.kept.addAll([for (final l in t.layers) l.id]); // stays in view, dimmed
      c.tryRun({
        'op': 'batch',
        'commands': [for (final l in t.layers) {'op': 'update_layer', 'layer': l.id, 'visible': on}],
      });
      return;
    }
    c.selectMany([for (final l in t.layers) l.id], add: _ctrl || _shift);
  }

  void _onTapUp(TapUpDetails d) {
    final p = d.localPosition;
    final row = _rowAt(p.dy);
    if (row == -1) {
      if (p.dx > _headerW) c.seek(_markerAt(p) ?? _timeAtX(p.dx)); // win-58: a flag goes exactly to its marker
      return;
    }
    if (row == 0) {
      c.selectCamera();
      _seekToNearbyKey(c.comp.camera.allKeyframeTimes(), p.dx);
      return;
    }
    if (p.dx <= _headerW && row <= _vp.rows.length && _vp.rows[row - 1].kind != 'layer') {
      _onTrackHeader(_vp.rows[row - 1], p.dx);
      return;
    }
    final l = _layerAt(p);
    // BULK (Agent N) >>> Ctrl/Cmd+click toggles, Shift+click selects a range, multi-select mode toggles.
    if (l != null && (_ctrl || c.multiSelectMode)) {
      c.toggleSelect(l.id);
      return;
    }
    if (l != null && _shift) {
      c.selectRange(l.id);
      return;
    }
    if (l == null && (_ctrl || _shift || c.multiSelectMode)) return;
    // <<< BULK (Agent N)
    c.select(l?.id);
    if (l != null) _seekToNearbyKey(l.allKeyframeTimes(), p.dx);
  }

  void _seekToNearbyKey(List<double> times, double x) {
    if (x < _headerW) return;
    for (final t in times) {
      if ((_xAtTime(t) - x).abs() < 10) {
        c.seek(t);
        return;
      }
    }
  }

  void _onLongPress(LongPressStartDetails d) {
    final l = _layerAt(d.localPosition);
    // BULK (Agent N): on a touch screen long-press starts multi-select mode (checkboxes).
    if (l != null && !_mouse) {
      HapticFeedback.mediumImpact();
      if (!c.multiSelectMode) {
        c.setMultiSelectMode(true);
        c.selectMany([l.id], add: true);
      } else {
        c.toggleSelect(l.id);
      }
      return;
    }
    if (l != null) {
      c.select(l.id);
      widget.onLayerMenu(l);
    }
  }

  void _onScaleStart(ScaleStartDetails d) {
    final p = d.localFocalPoint;
    _dragStartX = p.dx;
    if (d.pointerCount >= 2) {
      _drag = _Drag.zoom;
      _zoomBase = _vp.pxPerSec;
      return;
    }
    final row = _rowAt(p.dy);
    if (row == -1 && p.dx > _headerW) {
      _drag = _Drag.scrub;
      c.seek(_timeAtX(p.dx));
      return;
    }
    final l = p.dx > _headerW ? _layerAt(p, slop: _handleW) : null;
    if (l != null && !l.locked) {
      final x0 = _xAtTime(l.start), x1 = _xAtTime(l.end);
      if (p.dx >= x0 - _handleW && p.dx <= x1 + _handleW) {
        _dragLayer = l;
        _origStart = l.start;
        _origEnd = l.end;
        final selected = c.isSelected(l.id); // BULK (Agent N): any selected clip has trim handles
        if (p.dx < x0 + _handleW && selected) {
          _drag = _Drag.trimIn;
        } else if (p.dx > x1 - _handleW && selected) {
          _drag = _Drag.trimOut;
        } else {
          _drag = _Drag.move;
        }
        // BULK (Agent N) >>> keep a multi-selection; Alt+drag duplicates first and drags the copies.
        if (!c.isSelected(l.id)) c.select(l.id);
        c.beginGesture();
        _dragY = p.dy;
        _vp.layout(c);
        if (_drag == _Drag.move && HardwareKeyboard.instance.isAltPressed) {
          final copies = {for (final o in _dragSet(l)) o.id: Ids.next('L')};
          final err = c.tryRun({
            'op': 'batch',
            'commands': [for (final e in copies.entries) {'op': 'duplicate_layer', 'layer': e.key, 'new_id': e.value}],
          }, record: false);
          if (err == null) {
            c.selectMany(copies.values, primary: copies[l.id]);
            _dragLayer = c.comp.layerById(copies[l.id]!) ?? l;
          }
        }
        _origTimes
          ..clear()
          ..addAll({for (final o in _dragSet(_dragLayer!)) o.id: (o.start, o.end)});
        // <<< BULK (Agent N)
        return;
      }
    }
    // BULK (Agent N): rubber band with a mouse (or in phone multi-select mode) on empty space.
    if (row >= 0 && p.dx > _headerW && (_mouse || c.multiSelectMode)) {
      _drag = _Drag.marquee;
      _marqueeFrom = p;
      _marqueeBase = _ctrl || _shift || c.multiSelectMode ? c.selectedLayerIds : const [];
      _vp.marquee = Rect.fromPoints(p, p);
      return;
    }
    _drag = _Drag.scroll;
  }

  double _dragY = 0; // last pointer y of a clip drag (win-51)

  /// Row the dragged clip would move to: another track of the same sort, or
  /// one past the top to open a new video track. -1 = stays.
  int _dropRowAt(double y) {
    final l = _dragLayer;
    if (l == null || _origTimes.length != 1 || !TimelineOptions.instance.tracks) return -1;
    final from = _vp.rows.indexWhere((t) => t.layers.any((o) => o.id == l.id));
    final to = _rowAt(y) - 1;
    if (from < 0 || to == from) return -1;
    if (to < 0) return _vp.rows[from].kind == 'video' ? 0 : -1; // over the camera row: a new top track
    if (to >= _vp.rows.length || _vp.rows[to].kind != _vp.rows[from].kind) return -1;
    return to + 1;
  }

  /// Puts the dragged clip on the track it was dropped on.
  void _dropOnTrack() {
    final l = _dragLayer, r = _vp.dropRow;
    if (l == null || r < 0) return;
    if (l.type == LayerType.audio) {
      c.tryRun({'op': 'update_layer', 'layer': l.id, 'track': _vp.rows[r - 1].lane}, record: false);
      return;
    }
    final lane = r == 0 ? _vp.rows.first.lane + 1 : _vp.rows[r - 1].lane;
    c.tryRun({
      'op': 'batch',
      'commands': [
        {'op': 'update_layer', 'layer': l.id, 'track': lane},
        {'op': 'reorder_layer', 'layer': l.id, 'index': TrackLayout.indexForLane(c.comp.layers, l, lane)},
      ],
    }, record: false);
  }

  double _snap(double t, Layer self) {
    final threshold = 8 / _vp.pxPerSec;
    final candidates = <double>[0, c.time];
    candidates.addAll([for (final m in c.compMarkers) m.time]); // win-58
    for (final o in c.comp.layers) {
      if (o.id == self.id || _origTimes.containsKey(o.id)) continue; // BULK (Agent N): not to clips moving along
      candidates
        ..add(o.start)
        ..add(o.end);
    }
    for (final cnd in candidates) {
      if ((cnd - t).abs() < threshold) return cnd;
    }
    return c.comp.snapToFrame(t);
  }

  /// Runs an edit without re-sorting the tracks under the pointer: clips keep
  /// their rows until the drag ends.
  void _frozen(void Function() edit) {
    edit();
    _vp.freeze = true;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final p = d.localFocalPoint;
    _vp.freeze = _drag == _Drag.move || _drag == _Drag.trimIn || _drag == _Drag.trimOut;
    switch (_drag) {
      case _Drag.zoom:
        final focusT = _timeAtX(p.dx);
        _vp.pxPerSec = (_zoomBase * d.scale).clamp(_minZoom, _maxZoom).toDouble();
        _vp.scrollX = focusT * _vp.pxPerSec - (p.dx - _headerW);
        _clampScroll();
        _zoomChanged();
        setState(() {});
        break;
      case _Drag.scrub:
        c.seek(_timeAtX(p.dx));
        break;
      case _Drag.scroll:
        _vp.scrollX -= d.focalPointDelta.dx;
        _vp.scrollY -= d.focalPointDelta.dy;
        _clampScroll();
        setState(() {});
        break;
      case _Drag.marquee: // BULK (Agent N)
        final r = Rect.fromPoints(_marqueeFrom, p);
        setState(() => _vp.marquee = r);
        final hit = _inMarquee(r);
        c.selectMany([..._marqueeBase, ...hit], primary: hit.isEmpty ? null : hit.first);
        break;
      case _Drag.move when _origTimes.length > 1: // BULK (Agent N): move every selected clip together
        final l = _dragLayer!;
        final dt = (p.dx - _dragStartX) / _vp.pxPerSec;
        final minStart = _origTimes.values.map((v) => v.$1).reduce(math.min);
        var ns = _origStart + math.max(dt, -minStart);
        final snappedStart = _snap(ns, l);
        final snappedEnd = _snap(ns + l.duration, l);
        ns = (snappedStart - ns).abs() <= (snappedEnd - (ns + l.duration)).abs() ? snappedStart : snappedEnd - l.duration;
        final shift = math.max(ns - _origStart, -minStart);
        c.tryRun({
          'op': 'batch',
          'commands': [
            for (final e in _origTimes.entries) {'op': 'update_layer', 'layer': e.key, 'start': math.max(0.0, e.value.$1 + shift)},
          ],
        }, record: false);
        break;
      case _Drag.trimIn when _origTimes.length > 1: // BULK (Agent N): trim every selected clip by the same amount
        final dt = _snap(_origStart + (p.dx - _dragStartX) / _vp.pxPerSec, _dragLayer!) - _origStart;
        c.tryRun({
          'op': 'batch',
          'commands': [
            for (final e in _origTimes.entries)
              {'op': 'trim_layer', 'layer': e.key, 'in': (e.value.$1 + dt).clamp(0.0, e.value.$2 - c.comp.frameDuration)},
          ],
        }, record: false);
        break;
      case _Drag.trimOut when _origTimes.length > 1: // BULK (Agent N)
        final dt = _snap(_origEnd + (p.dx - _dragStartX) / _vp.pxPerSec, _dragLayer!) - _origEnd;
        c.tryRun({
          'op': 'batch',
          'commands': [
            for (final e in _origTimes.entries)
              {'op': 'trim_layer', 'layer': e.key, 'out': math.max(e.value.$2 + dt, e.value.$1 + c.comp.frameDuration)},
          ],
        }, record: false);
        break;
      case _Drag.move:
        final l = _dragLayer!;
        final dt = (p.dx - _dragStartX) / _vp.pxPerSec;
        var ns = math.max(0.0, _origStart + dt);
        final snappedStart = _snap(ns, l);
        final snappedEnd = _snap(ns + l.duration, l);
        ns = (snappedStart - ns).abs() <= (snappedEnd - (ns + l.duration)).abs()
            ? snappedStart
            : snappedEnd - l.duration;
        _dragY = p.dy;
        _vp.dropRow = _dropRowAt(_dragY); // win-51
        _frozen(() => c.tryRun({'op': 'update_layer', 'layer': l.id, 'start': math.max(0.0, ns)}, record: false));
        break;
      case _Drag.trimIn:
        final l = _dragLayer!;
        final t = _snap(_origStart + (p.dx - _dragStartX) / _vp.pxPerSec, l);
        c.tryRun({'op': 'trim_layer', 'layer': l.id, 'in': t.clamp(0.0, _origEnd - c.comp.frameDuration)},
            record: false);
        break;
      case _Drag.trimOut:
        final l = _dragLayer!;
        final t = _snap(_origEnd + (p.dx - _dragStartX) / _vp.pxPerSec, l);
        c.tryRun({'op': 'trim_layer', 'layer': l.id, 'out': math.max(t, l.start + c.comp.frameDuration)},
            record: false);
        break;
      case _Drag.none:
        break;
    }
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (_drag == _Drag.move) _dropOnTrack(); // win-51
    _vp.freeze = false;
    _vp.dropRow = -1;
    if (_drag == _Drag.move || _drag == _Drag.trimIn || _drag == _Drag.trimOut) {
      c.endGesture();
      setState(() => _vp.layout(c, force: true));
    }
    if (_drag == _Drag.marquee) setState(() => _vp.marquee = null); // BULK (Agent N)
    _vp.freeze = false;
    _origTimes.clear(); // BULK (Agent N)
    _drag = _Drag.none;
    _dragLayer = null;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      _size = Size(box.maxWidth, box.maxHeight);
      _vp.layout(c);
      _afterFrame(); // win-58
      return Listener(
        onPointerSignal: _onPointerSignal,
        onPointerDown: (e) => _pointerKind = e.kind, // BULK (Agent N)
        child: MouseRegion(
          cursor: _cursor,
          onHover: _onHover,
          onExit: (_) => setState(() {
            _vp.hoverRow = -2;
            _vp.hoverLayer = null;
          }),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _onTapUp,
            onSecondaryTapUp: _onSecondaryTap,
            onLongPressStart: _onLongPress,
            onScaleStart: _onScaleStart,
            onScaleUpdate: _onScaleUpdate,
            onScaleEnd: _onScaleEnd,
            // win-51: the clips repaint on edits and scrolling only; during
            // playback just the playhead moves.
            child: Stack(children: [
              RepaintBoundary(
                child: CustomPaint(size: _size, painter: _TimelinePainter(c, _vp, Listenable.merge([c, _vp.scrolled, TimelineMedia.loaded]))),
              ),
              RepaintBoundary(
                child: CustomPaint(size: _size, painter: _PlayheadPainter(c, _vp, Listenable.merge([c.timeNotifier, c, _vp.scrolled]))),
              ),
              if (TimelineOptions.instance.graph) // win-56: same ruler, zoom and scroll
                Positioned(
                  left: 0,
                  right: 0,
                  top: _rulerH,
                  bottom: 0,
                  child: ValueListenableBuilder<int>(
                    valueListenable: _vp.scrolled,
                    builder: (_, _, _) => GraphPane(
                      c: c,
                      headerW: _headerW,
                      pxPerSec: _vp.pxPerSec,
                      scrollX: _vp.scrollX,
                      onScroll: (dx) => setState(() {
                        _vp.scrollX += dx;
                        _clampScroll();
                      }),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );
    });
  }
}

double _tx(_Viewport vp, double t) => _headerW + t * vp.pxPerSec - vp.scrollX;

void _label(Canvas canvas, String s, Offset at, double maxW,
    {required Color color, double size = 11, FontWeight weight = FontWeight.w500, bool tabular = false}) {
  if (maxW < 8 || s.isEmpty) return;
  final tp = TextPainter(
    text: TextSpan(
        text: s,
        style: TextStyle(
            fontFamily: MA.fontFamily, color: color, fontSize: size, fontWeight: weight, fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null)),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: maxW);
  tp.paint(canvas, at);
}

void _icon(Canvas canvas, IconData icon, Offset at, double size, Color color) {
  final tp = TextPainter(
    text: TextSpan(text: String.fromCharCode(icon.codePoint), style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: size, color: color)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, at);
}

/// Playhead line and the timecode in the corner (repaints while playing).
class _PlayheadPainter extends CustomPainter {
  final EditorController c;
  final _Viewport vp;
  _PlayheadPainter(this.c, this.vp, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    _label(canvas, formatTime(c.time, c.comp.fps), const Offset(12, 7), _headerW - 16, color: MA.accentHi, size: 11.5, weight: FontWeight.w700, tabular: true);
    final px = _tx(vp, c.time);
    if (px < _headerW - 0.5 || px > size.width + 8) return;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(_headerW - 7, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(px - 3, _rulerH, 6, size.height), Paint()..color = MA.accent.withValues(alpha: 0.10));
    canvas.drawRect(Rect.fromLTWH(px - 0.75, 10, 1.5, size.height), Paint()..color = MA.accentHi);
    final head = Path()
      ..moveTo(px - 6, 4)
      ..lineTo(px + 6, 4)
      ..lineTo(px + 6, 13)
      ..lineTo(px, 20)
      ..lineTo(px - 6, 13)
      ..close();
    canvas.drawPath(head, Paint()..color = MA.accent);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PlayheadPainter old) => true;
}

class _TimelinePainter extends CustomPainter {
  final EditorController c;
  final _Viewport vp;
  _TimelinePainter(this.c, this.vp, Listenable repaint) : super(repaint: repaint);

  static final _bg = Paint()..color = const Color(0xFF0B0D10);
  static final _lane = Paint()..color = const Color(0xFF101317);
  static final _header = Paint()..color = MElevation.e2;
  static final _line = Paint()
    ..color = const Color(0xFF1C2026)
    ..strokeWidth = 1;
  static const _multi = MA.accent2;

  static const _kindIcon = {
    'video': Icons.layers_outlined,
    'voice': Icons.mic_none_rounded,
    'music': Icons.music_note_rounded,
    'sfx': Icons.bolt_rounded,
    'ambience': Icons.graphic_eq_rounded,
  };
  static const _kindName = {'video': 'Video', 'voice': 'Voice', 'music': 'Music', 'sfx': 'SFX', 'ambience': 'Ambience'};

  /// Audio tracks get their own colours, so voice, music and SFX read at a glance.
  static Color colorOf(TimelineTrack t, Layer l) => switch (t.kind) {
        'voice' => const Color(0xFF5FB58A),
        'music' => const Color(0xFF6F8FE0),
        'sfx' => const Color(0xFFD08A4E),
        'ambience' => const Color(0xFF8D7BC4),
        _ => layerColor(l.type),
      };

  double x(double t) => _tx(vp, t);

  @override
  void paint(Canvas canvas, Size size) {
    vp.layout(c);
    final comp = c.comp;
    canvas.drawRect(Offset.zero & size, _bg);

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(_headerW, _rulerH, size.width, size.height));
    _grid(canvas, size);
    final view = Rect.fromLTRB(_headerW, _rulerH, size.width, size.height);
    for (int r = 0; r <= vp.rows.length; r++) {
      final top = _rulerH + vp.tops[r] - vp.scrollY;
      final h = r == 0 ? _cameraRowH : _Viewport.heightOf(vp.rows[r - 1]);
      if (top > size.height || top + h < _rulerH) continue;
      canvas.drawRect(Rect.fromLTWH(_headerW, top, size.width, h - 1), _lane..color = _laneColor(r));
      canvas.drawLine(Offset(_headerW, top + h - 0.5), Offset(size.width, top + h - 0.5), _line);
      if (r == vp.dropRow) {
        canvas.drawRect(Rect.fromLTWH(_headerW, top, size.width, h - 1), Paint()..color = MA.accent.withValues(alpha: 0.14));
      }
      if (r == 0) {
        for (final t in comp.camera.allKeyframeTimes()) {
          _diamond(canvas, Offset(x(t), top + h / 2), MLayer.keyframe);
        }
        continue;
      }
      final track = vp.rows[r - 1];
      for (final l in track.layers.reversed) {
        if (!c.isSelected(l.id)) _clip(canvas, view, track, l, top, h);
      }
      for (final l in track.layers.reversed) {
        if (c.isSelected(l.id)) _clip(canvas, view, track, l, top, h);
      }
    }
    final endX = x(comp.duration);
    if (endX < size.width) {
      canvas.drawRect(Rect.fromLTWH(endX, _rulerH, size.width - endX, size.height), Paint()..color = const Color(0x73000000));
      canvas.drawLine(Offset(endX, _rulerH), Offset(endX, size.height), Paint()..color = MA.strokeHi);
    }
    final m = vp.marquee;
    if (m != null) {
      canvas.drawRect(m, Paint()..color = _multi.withValues(alpha: 0.16));
      canvas.drawRect(
          m,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = _multi);
    }
    canvas.restore();

    _headers(canvas, size);
    _ruler(canvas, size);
  }

  Color _laneColor(int r) {
    if (r == vp.hoverRow) return const Color(0xFF171B20);
    if (r == 0) return const Color(0xFF0D0F12);
    return vp.rows[r - 1].isAudio ? const Color(0xFF0E1215) : const Color(0xFF111418);
  }

  void _headers(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, _rulerH, _headerW, size.height - _rulerH));
    canvas.drawRect(Rect.fromLTWH(0, _rulerH, _headerW, size.height), _header);
    for (int r = 0; r <= vp.rows.length; r++) {
      final top = _rulerH + vp.tops[r] - vp.scrollY;
      final h = r == 0 ? _cameraRowH : _Viewport.heightOf(vp.rows[r - 1]);
      if (top > size.height || top + h < _rulerH) continue;
      final t = r == 0 ? null : vp.rows[r - 1];
      final one = t != null && t.kind == 'layer' ? t.layers.first : null;
      final selected = r == 0 ? c.cameraSelected : (one != null ? c.isSelected(one.id) : t!.layers.any((l) => c.isSelected(l.id)));
      if (selected || r == vp.hoverRow) {
        canvas.drawRect(Rect.fromLTWH(0, top, _headerW, h - 1), Paint()..color = selected ? MA.accent.withValues(alpha: 0.10) : MA.hover);
      }
      canvas.drawLine(Offset(0, top + h - 0.5), Offset(_headerW, top + h - 0.5), _line);
      final color = t == null ? MLayer.camera : colorOf(t, t.layers.first);
      canvas.drawRect(Rect.fromLTWH(0, top + 5, 3, h - 11), Paint()..color = color.withValues(alpha: selected ? 1 : 0.75));
      final mid = top + h / 2;
      if (t == null) {
        _icon(canvas, Icons.videocam_outlined, Offset(11, mid - 7), 14, MA.textDim);
        _label(canvas, 'Camera · ${c.comp.camera.mode.name == 'threeD' ? '3D' : c.comp.camera.mode.name == 'twoD' ? '2D' : 'off'}', Offset(31, mid - 7), _headerW - 38, color: MA.textDim);
        continue;
      }
      final on = t.layers.any((l) => l.visible);
      if (one != null) {
        final box = c.multiSelectMode;
        if (box) _checkbox(canvas, Offset(9, mid - 7), selected);
        _label(canvas, one.name, Offset(box ? 30 : 11, mid - 7), _headerW - (box ? 36 : 18), color: on ? MA.text : MA.textFaint, size: 11.5);
        continue;
      }
      _icon(canvas, _kindIcon[t.kind] ?? Icons.layers_outlined, Offset(11, mid - 7.5), 15, on ? color : MA.textFaint);
      _label(canvas, t.label, Offset(32, mid - 14), 40, color: on ? MA.text : MA.textFaint, size: 12, weight: FontWeight.w700, tabular: true);
      _label(canvas, '${_kindName[t.kind]} · ${t.layers.length}', Offset(32, mid + 1), _headerW - 64, color: MA.textFaint, size: 9.5);
      _icon(
          canvas,
          t.isAudio ? (on ? Icons.volume_up_rounded : Icons.volume_off_rounded) : (on ? Icons.visibility_outlined : Icons.visibility_off_outlined),
          Offset(_headerW - 24, mid - 7.5),
          15,
          on ? MA.textDim : MA.danger);
    }
    canvas.drawLine(Offset(_headerW - 0.5, _rulerH), Offset(_headerW - 0.5, size.height), Paint()..color = MA.strokeHi);
    canvas.restore();
  }

  void _checkbox(Canvas canvas, Offset at, bool on) {
    final r = RRect.fromRectAndRadius(at & const Size(14, 14), const Radius.circular(3));
    canvas.drawRRect(
        r,
        Paint()
          ..style = on ? PaintingStyle.fill : PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = on ? MA.accent : MA.textDim);
    if (on) _icon(canvas, Icons.check_rounded, at + const Offset(1, 1), 12, MA.onAccent);
  }

  void _clip(Canvas canvas, Rect view, TimelineTrack track, Layer l, double top, double h) {
    final x0 = x(l.start), x1 = math.max(x(l.end), x0 + 2);
    if (x1 <= view.left || x0 >= view.right) return;
    final selected = c.isSelected(l.id), primary = l.id == c.selectedLayerId;
    final hovered = vp.hoverLayer?.id == l.id;
    final base = colorOf(track, l);
    final box = Rect.fromLTRB(x0 + 0.5, top + 2, x1 - 0.5, top + h - 3);
    final rr = RRect.fromRectAndRadius(box, Radius.circular(math.min(4, box.width / 2)));
    final a = l.visible ? 1.0 : 0.35;
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(box, Paint()..color = MElevation.e3);
    canvas.drawRect(
        box,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
            base.withValues(alpha: (selected ? 0.62 : hovered ? 0.52 : 0.42) * a),
            base.withValues(alpha: (selected ? 0.40 : hovered ? 0.32 : 0.24) * a),
          ]).createShader(box));
    final media = l.mediaId == null ? null : c.project.media[l.mediaId];
    final seen = Rect.fromLTRB(math.max(box.left, view.left), box.top, math.min(box.right, view.right), box.bottom);
    var textX = box.left + 7;
    if (media != null && seen.width > 6) {
      if (l.type == LayerType.audio || l.type == LayerType.video) {
        final peaks = l.type == LayerType.audio ? TimelineMedia.peaks(media) : null;
        if (peaks != null) {
          _wave(canvas, seen, box, l, peaks.columns, peaks.peak, Color.lerp(base, Colors.white, 0.45)!.withValues(alpha: 0.75 * a), h > 30 && box.width > 60);
        }
      } else if (l.type == LayerType.image && box.width > 30) {
        final img = TimelineMedia.thumb(media.path);
        if (img != null) {
          final w = math.min(box.width - 4, box.height * img.width / img.height);
          final dst = Rect.fromLTWH(box.left, box.top, w, box.height);
          final sw = img.height * w / box.height;
          canvas.drawImageRect(img, Rect.fromLTWH((img.width - sw) / 2, 0, sw, img.height.toDouble()), dst,
              Paint()
                ..filterQuality = FilterQuality.medium
                ..color = Color.fromRGBO(255, 255, 255, a));
          textX = dst.right + 7;
        }
      }
    }
    canvas.drawRect(Rect.fromLTWH(box.left, box.top, box.width, 2), Paint()..color = base.withValues(alpha: a));
    // Names stay readable while a long clip scrolls out on the left.
    textX = math.max(textX, view.left + 6);
    final audio = track.isAudio;
    final name = '${l.is3D ? '3D  ' : ''}${_short(l.name)}${l.speed != 1 ? '  ${l.speed}×' : ''}';
    _label(canvas, name, Offset(textX, box.top + (audio ? 4 : (h > 40 ? 7 : 6))), math.max(0.0, box.right - textX - 5),
        color: l.visible ? MA.text : MA.textFaint, size: audio ? 10 : 11, weight: FontWeight.w600);
    // win-60: a locked scene, a picture stretched beyond its size
    final locked = l.type == LayerType.comp && (c.project.comps[l.compId]?.locked ?? false);
    var badge = math.min(box.right, view.right) - 17;
    for (final (on, icon, color) in [(locked, Icons.lock_rounded, MA.accentHi), (c.soft.containsKey(l.id), Icons.warning_amber_rounded, MA.warning)]) {
      if (!on || badge < math.max(box.left, view.left) + 4) continue;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(badge - 2, box.top + 3, 16, 16), const Radius.circular(3)), Paint()..color = const Color(0xB3101317));
      _icon(canvas, icon, Offset(badge, box.top + 5), 12, color);
      badge -= 18;
    }
    canvas.restore();
    if (!selected && c.touchedByClaude(l.id)) { // win-56: Claude just changed this one
      canvas.drawRRect(RRect.fromRectAndRadius(box.deflate(0.8), const Radius.circular(4)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = const Color(0xFFE8A06A));
    }
    if (selected || hovered) {
      canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = selected ? 1.6 : 1
            ..color = selected ? (primary ? MA.accentHi : _multi) : Colors.white38);
    }
    if (selected && box.width > 14) {
      final hp = Paint()..color = primary ? MA.accentHi : _multi;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(box.left, box.top, 4, box.height), const Radius.circular(2)), hp);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(box.right - 4, box.top, 4, box.height), const Radius.circular(2)), hp);
    }
    // Keyframes: every one on the selected clip, one per few pixels elsewhere.
    var last = double.negativeInfinity;
    for (final t in l.allKeyframeTimes()..sort()) {
      final kx = x(t);
      if (kx < view.left - 4 || kx > view.right + 4 || (!selected && kx - last < 7)) continue;
      last = kx;
      _diamond(canvas, Offset(kx, box.bottom - 5), MLayer.keyframe.withValues(alpha: selected ? 1 : 0.55), selected ? 4 : 3);
    }
  }

  /// "SFX phone turns" on the SFX track is just "phone turns".
  static String _short(String n) => n.replaceFirst(RegExp(r'^(SFX|MUSIC|VOICE)[ :·|-]+', caseSensitive: false), '');

  void _wave(Canvas canvas, Rect seen, Rect box, Layer l, Float32List Function(double, double, int) columns, double peak, Color color, bool below) {
    if (peak < 1e-4) return;
    double src(double px) => l.sourceIn + ((px - x(l.start)) / vp.pxPerSec) * l.speed;
    final n = seen.width.floor();
    final cols = columns(src(seen.left), src(seen.left + n), n);
    final area = below ? Rect.fromLTRB(seen.left, box.top + 13, seen.right, box.bottom - 1) : Rect.fromLTRB(seen.left, box.top + 3, seen.right, box.bottom - 1);
    final mid = area.center.dy, k = area.height / 2 / peak;
    final pts = Float32List(n * 4);
    for (int i = 0; i < n; i++) {
      final px = seen.left + i + 0.5;
      pts[i * 4] = px;
      pts[i * 4 + 1] = mid - math.max(0.3, cols[i * 2 + 1] * k);
      pts[i * 4 + 2] = px;
      pts[i * 4 + 3] = mid - math.min(-0.3, cols[i * 2] * k);
    }
    canvas.drawRawPoints(
        ui.PointMode.lines,
        pts,
        Paint()
          ..color = color
          ..strokeWidth = 1);
  }

  static const _steps = [0.1, 0.25, 0.5, 1.0, 2.0, 5.0, 10.0, 15.0, 30.0, 60.0, 120.0, 300.0, 600.0];
  double get _step => _steps.firstWhere((s) => s * vp.pxPerSec >= 74, orElse: () => 1800.0);

  void _grid(Canvas canvas, Size size) {
    final step = _step;
    final p = Paint()..color = const Color(0xFF15191E);
    for (var i = math.max(0, (vp.scrollX / vp.pxPerSec / step).floor()); x(i * step) < size.width; i++) {
      canvas.drawLine(Offset(x(i * step), _rulerH), Offset(x(i * step), size.height), p);
    }
  }

  void _ruler(Canvas canvas, Size size) {
    final fps = c.comp.fps, step = _step;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, _rulerH), _header);
    canvas.drawLine(const Offset(0, _rulerH - 0.5), Offset(size.width, _rulerH - 0.5), Paint()..color = MA.strokeHi);
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(_headerW, 0, size.width, _rulerH));
    final major = Paint()..color = MA.textFaint, minor = Paint()..color = MA.strokeHi;
    for (var i = math.max(0, (vp.scrollX / vp.pxPerSec / step).floor()); x(i * step) < size.width; i++) {
      final t = i * step, tx = x(t);
      canvas.drawLine(Offset(tx, _rulerH - 10), Offset(tx, _rulerH - 1), major);
      _label(canvas, formatTime(t, fps).substring(t >= 60 ? 0 : 3), Offset(tx + 4, 5), 64, color: MA.textDim, size: 9.5, tabular: true);
      for (int k = 1; k < 4; k++) {
        final mx = x(t + step / 4 * k);
        canvas.drawLine(Offset(mx, _rulerH - 5), Offset(mx, _rulerH - 1), minor);
      }
    }
    var free = double.negativeInfinity; // names only where there is room
    for (final m in c.comp.markers) {
      if (m.layerId != null) continue;
      final mx = x(m.time);
      if (mx < _headerW - 40 || mx > size.width) continue;
      final p = Paint()..color = Color(m.color);
      canvas.drawPath(Path()..addPolygon([Offset(mx, _rulerH - 1), Offset(mx - 4, _rulerH - 9), Offset(mx + 4, _rulerH - 9)], true), p);
      if (mx > free && m.label.isNotEmpty) {
        _label(canvas, m.label, Offset(mx + 6, _rulerH - 13), 60, color: Color(m.color), size: 9.5, weight: FontWeight.w700);
        free = mx + 30;
      }
    }
    canvas.restore();
  }

  void _diamond(Canvas canvas, Offset p, Color color, [double r = 4.5]) {
    final path = Path()
      ..moveTo(p.dx, p.dy - r)
      ..lineTo(p.dx + r, p.dy)
      ..lineTo(p.dx, p.dy + r)
      ..lineTo(p.dx - r, p.dy)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TimelinePainter old) => true;
}
