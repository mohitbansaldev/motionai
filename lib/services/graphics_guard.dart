import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'app_log.dart';
import 'export_resume.dart' show isGraphicsLost;

/// win-60: the graphics driver can drop the app's drawing context (memory full,
/// driver update, sleep). Nothing is drawn after that until the app starts
/// again, so MotionAI saves, starts itself again and opens the same project.
class GraphicsGuard {
  GraphicsGuard._();

  /// True once the context is gone.
  static final ValueNotifier<bool> lost = ValueNotifier(false);

  /// Saves the open work before the restart (set by the app).
  static Future<void> Function()? save;

  /// Something else needs the app now (an export restarts it by itself).
  static bool Function()? busy;

  static Timer? _timer;

  static void install() {
    if (!Platform.isWindows) return;
    _timer ??= Timer.periodic(const Duration(seconds: 15), (_) => probe());
  }

  /// Draws one pixel; tells whether drawing still works.
  static Future<bool> probe() async {
    if (lost.value) return false;
    try {
      final r = ui.PictureRecorder();
      ui.Canvas(r).drawRect(const ui.Rect.fromLTWH(0, 0, 1, 1), ui.Paint()..color = const ui.Color(0xFFFFFFFF));
      final pic = r.endRecording();
      final img = await pic.toImage(1, 1);
      await img.toByteData();
      img.dispose();
      pic.dispose();
      return true;
    } catch (e) {
      return !report(e);
    }
  }

  /// Any drawing error passes here; true when it means the context is gone.
  static bool report(Object e) {
    if (!isGraphicsLost(e)) return false;
    if (!lost.value) {
      AppLog.error('graphics', 'The graphics driver dropped the drawing context: $e');
      lost.value = true;
      Timer(const Duration(seconds: 6), () => restart());
    }
    return true;
  }

  static Future<File> _note() async => File('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}restarted.txt');

  /// Saves and starts MotionAI again. [asked]: by the user or Claude; else at
  /// most once in three minutes, so a broken driver does not make it loop.
  static Future<bool> restart({bool asked = false}) async {
    if (!Platform.isWindows || (busy?.call() ?? false)) return false;
    try {
      final f = await _note();
      if (!asked) {
        final last = await f.exists() ? DateTime.tryParse((await f.readAsString()).trim()) : null;
        if (last != null && DateTime.now().difference(last).inMinutes < 3) return false;
      }
      await save?.call();
      await f.parent.create(recursive: true);
      await f.writeAsString(DateTime.now().toIso8601String(), flush: true);
      await Process.start(Platform.resolvedExecutable, const [], mode: ProcessStartMode.detached);
      exit(0);
    } catch (e) {
      AppLog.error('graphics', 'Could not start again: $e');
      return false;
    }
  }

  /// Started by [restart] just now: the project is opened without asking.
  static Future<bool> justRestarted() async {
    try {
      final f = await _note();
      final at = DateTime.tryParse((await f.readAsString()).trim());
      return at != null && DateTime.now().difference(at).inSeconds < 60;
    } catch (_) {
      return false;
    }
  }
}
