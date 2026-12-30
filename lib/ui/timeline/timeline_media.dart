import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../../audio/auto_peaks.dart';
import '../../core/model/project.dart';
import '../../platform/win_tools.dart';

/// win-51: how the timeline is shown (kept between sessions).
class TimelineOptions extends ChangeNotifier {
  TimelineOptions._() {
    _load();
  }
  static final TimelineOptions instance = TimelineOptions._();

  /// Tracks with many clips each (PC) or one layer per row (phone).
  bool tracks = !(Platform.isAndroid || Platform.isIOS);

  /// Show layers that are switched off too (tracks view leaves them out).
  bool hidden = false;

  /// Layers switched off from a track header: they stay in view, dimmed.
  final Set<String> kept = {};

  /// win-56: the graph editor in place of the rows.
  bool graph = false;
  void setGraph(bool v) {
    if (v == graph) return;
    graph = v;
    notifyListeners();
  }

  void setTracks(bool v) {
    if (v == tracks) return;
    tracks = v;
    notifyListeners();
    _save();
  }

  void setHidden(bool v) {
    if (v == hidden) return;
    hidden = v;
    if (!v) kept.clear();
    notifyListeners();
  }

  static Future<File> _file() async => File('${(await WinTools.dataDir('settings')).path}${Platform.pathSeparator}timeline.txt');

  Future<void> _load() async {
    if (!Platform.isWindows) return;
    try {
      final f = await _file();
      if (await f.exists() && (await f.readAsString()).trim() == 'layers') {
        tracks = false;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    if (!Platform.isWindows) return;
    try {
      await (await _file()).writeAsString(tracks ? 'tracks' : 'layers');
    } catch (_) {}
  }
}

/// win-51: small pictures and waveforms for timeline clips, loaded one at a
/// time in the background; [loaded] fires when a new one is ready.
class TimelineMedia {
  TimelineMedia._();

  static final ValueNotifier<int> loaded = ValueNotifier(0);
  static final Map<String, ui.Image?> _thumbs = {};
  static final Map<String, AudioPeaks?> _peaks = {};
  static final List<Future<void> Function()> _queue = [];
  static bool _busy = false;

  static void _add(Future<void> Function() job) {
    _queue.add(job);
    if (_busy) return;
    _busy = true;
    unawaited(_work());
  }

  static Future<void> _work() async {
    while (_queue.isNotEmpty) {
      try {
        await _queue.removeAt(0)();
        loaded.value++;
      } catch (_) {
        // Missing or unreadable file: the clip is drawn without a picture.
      }
    }
    _busy = false;
  }

  static ui.Image? thumb(String path) {
    if (!_thumbs.containsKey(path)) {
      _thumbs[path] = null;
      _add(() async {
        final buffer = await ui.ImmutableBuffer.fromFilePath(path);
        final codec = await ui.instantiateImageCodecFromBuffer(buffer, targetHeight: 80);
        _thumbs[path] = (await codec.getNextFrame()).image;
        codec.dispose();
      });
    }
    return _thumbs[path];
  }

  static AudioPeaks? peaks(MediaAsset m) {
    if (!_peaks.containsKey(m.path)) {
      _peaks[m.path] = null;
      _add(() async => _peaks[m.path] = await AudioPeaks.load(m));
    }
    return _peaks[m.path];
  }
}
