// win-30: keeps MotionAI light — caps Flutter's decoded-image cache and, when
// the process grows past a limit, drops caches that rebuild on demand.
import 'dart:async';
import 'dart:io' show Platform, ProcessInfo;

import 'package:flutter/painting.dart';

import 'app_log.dart';

class MemoryGuard {
  MemoryGuard._();

  /// Decoded images Flutter may keep (bytes). Photos are decoded at about
  /// the size they are shown, so this holds a busy scene.
  static const imageCacheBytes = 640 << 20; // win-54: whole scenes stay loaded

  /// Above this resident size (MB) caches are trimmed.
  static int trimAtMb = 3072;

  /// While exporting, a trim would drop pictures in the middle of the video
  /// (frames without them) and decode everything again: use higher limits.
  static const exportImageCacheBytes = 1 << 30;
  static const exportTrimAtMb = 6144;
  static bool _exporting = false;
  static set exporting(bool v) {
    if (v == _exporting) return;
    _exporting = v;
    PaintingBinding.instance.imageCache.maximumSizeBytes = v ? exportImageCacheBytes : imageCacheBytes;
  }

  static bool get exportIsHigh => ProcessInfo.currentRss ~/ (1 << 20) > exportTrimAtMb;

  static int get _limitMb => _exporting ? exportTrimAtMb : trimAtMb;

  static Timer? _timer;
  static int trims = 0;

  static void install() {
    final cache = PaintingBinding.instance.imageCache;
    cache.maximumSizeBytes = imageCacheBytes;
    cache.maximumSize = 600;
    if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) return;
    _timer ??= Timer.periodic(const Duration(seconds: 6), (_) => check());
  }

  /// Trims when over the limit; returns true when it did.
  static bool check() {
    // win-56: during an export the export itself looks after memory (it waits,
    // then loads its pictures again). A trim from here emptied frames.
    if (_exporting) return false;
    final mb = ProcessInfo.currentRss ~/ (1 << 20);
    final limit = _limitMb;
    if (mb < limit) return false;
    trim('RAM $mb MB > $limit MB');
    return true;
  }

  static void trim(String why) {
    final cache = PaintingBinding.instance.imageCache;
    cache.clear();
    cache.clearLiveImages();
    trims++;
    AppLog.warning('memory', 'Trimmed image caches ($why)');
  }
}
