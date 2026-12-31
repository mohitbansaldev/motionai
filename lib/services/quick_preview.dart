import 'dart:io';
import 'dart:math' as math;

import 'package:path_provider/path_provider.dart';

import '../core/model/project.dart';
import '../remote/remote_export.dart';
import '../remote/remote_jobs.dart';

/// win-60: a few seconds of the video as a small mp4, to judge moves and sound
/// at full speed without an export. Kept in Documents\MotionAI_Files\previews.
class QuickPreview {
  static const seconds = 8.0, shortSide = 540, keep = 20;

  /// The stretch shown for a playhead at [t]: it starts a moment before it.
  static (double, double) around(double t, double duration, {double length = seconds}) {
    final len = math.min(length, duration);
    final from = (t - 0.5).clamp(0.0, math.max(0.0, duration - len)).toDouble();
    return (from, from + len);
  }

  static Future<Directory> folder() async =>
      Directory([(await getApplicationDocumentsDirectory()).path, 'MotionAI_Files', 'previews'].join(Platform.pathSeparator));

  static Future<RemoteExport> settings(RemoteJob job, Project p, double from, double to) async {
    final d = await folder();
    await d.create(recursive: true);
    await _tidy(d);
    final name = p.name.replaceAll(RegExp(r'[^\w\- ]'), '').trim();
    return RemoteExport(
      job: job, shortSide: shortSide, high: false, from: from, to: to, folder: d.path, separate: true,
      fileName: '${name.isEmpty ? 'preview' : name}_${from.toStringAsFixed(0)}-${to.toStringAsFixed(0)}s_${DateTime.now().millisecondsSinceEpoch}.mp4',
    );
  }

  /// Only the newest [keep] previews stay.
  static Future<void> _tidy(Directory d) async {
    try {
      final files = [await for (final f in d.list()) if (f is File && f.path.endsWith('.mp4')) f];
      final timed = [for (final f in files) (f, (await f.stat()).modified)]..sort((a, b) => b.$2.compareTo(a.$2));
      for (final (f, _) in timed.skip(keep - 1)) {
        await f.delete();
      }
    } catch (_) {} // one may be open in a player
  }
}
