// win-56: the export runs in its own MotionAI process. If the graphics driver
// or the export dies, the editor stays open and nothing is lost: the export is
// started again and goes on from its finished pieces.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/model/project.dart';
import '../remote/remote_export.dart';
import 'app_log.dart';
import 'export_resume.dart';

/// Exit code of an export process that wants to be started again.
const exportRestartCode = 3;

class ExportProcess extends ChangeNotifier {
  ExportProcess._(this.name, this.dir, this.remote);

  /// The one running (or last run) export; null = none yet.
  static final ValueNotifier<ExportProcess?> current = ValueNotifier(null);
  static bool get busy => current.value?.remote.job.running ?? false;

  /// Starts the program with [args] (replaced in tests).
  static Future<Process> Function(List<String> args) launch =
      (args) => Process.start(Platform.resolvedExecutable, args, workingDirectory: File(Platform.resolvedExecutable).parent.path);

  /// How long a process may be silent before it counts as hanging.
  static Duration silence = const Duration(seconds: 90);
  static Duration poll = const Duration(milliseconds: 400);
  static const maxRestarts = 3;

  final String name;
  final Directory dir;
  final RemoteExport remote;
  Map<String, dynamic> status = const {};
  bool _cancel = false;
  int restarts = 0;

  int get percent => (status['percent'] as num? ?? 0).round();

  /// Files of one export: the project as it is now (later edits do not get in),
  /// the settings, the status written by the process, and "cancel".
  static File projectFile(Directory d) => File('${d.path}${Platform.pathSeparator}project.json');
  static File noteFile(Directory d) => File('${d.path}${Platform.pathSeparator}settings.json');
  static File statusFile(Directory d) => File('${d.path}${Platform.pathSeparator}status.json');
  static File cancelFile(Directory d) => File('${d.path}${Platform.pathSeparator}cancel');

  /// Exports [p] in a process of its own. Ends [remote]'s job. Returns false
  /// when it never got going (then export inside the app instead).
  static Future<bool> run(Project p, RemoteExport remote, {required Directory temp, String encoder = 'auto'}) async {
    final dir = await temp.createTemp('motionai_export_');
    await projectFile(dir).writeAsString(jsonEncode(p.toJson()), flush: true);
    final e = ExportProcess._(p.name, dir, remote);
    current.value = e;
    remote.job
      ..background = true
      ..probe = (() => {'phase': 'rendering', ...e.status, 'separate': true, if (e.restarts > 0) 'restarts': e.restarts})
      ..onCancel = e.cancel;
    try {
      return await e._watch(p, encoder);
    } finally {
      dir.delete(recursive: true).ignore();
      e.notifyListeners();
    }
  }

  void cancel() {
    _cancel = true;
    cancelFile(dir).writeAsString('1').ignore();
  }

  Future<bool> _watch(Project p, String encoder) async {
    var rendered = false;
    while (true) {
      final note = ExportNote(
        project: p.id, name: p.name, shortSide: remote.shortSide, high: remote.high, fps: remote.fps, from: remote.from, to: remote.to,
        encoder: remote.encoder ?? encoder, folder: remote.folder, fileName: remote.fileName, tries: restarts, auto: true,
      );
      await noteFile(dir).writeAsString(jsonEncode(note.toJson()), flush: true);
      try {
        await statusFile(dir).delete();
      } catch (_) {}
      final Process proc;
      try {
        proc = await launch(['--export', dir.path]);
      } catch (e) {
        AppLog.warning('export', 'The export process could not start: $e');
        return false;
      }
      proc.stdout.drain<void>().ignore();
      proc.stderr.drain<void>().ignore();
      int? code;
      unawaited(proc.exitCode.then((c) => code = c));
      var seen = DateTime.now();
      String last = '';
      while (code == null) {
        await Future<void>.delayed(poll);
        final text = await _read();
        if (text != null && text != last) {
          last = text;
          seen = DateTime.now();
          rendered = rendered || (status['frame'] as num? ?? 0) > 1;
          notifyListeners();
        }
        if (_cancel && DateTime.now().difference(seen) > const Duration(seconds: 15)) proc.kill();
        if (DateTime.now().difference(seen) > silence) {
          AppLog.warning('export', 'The export process does not answer: stopped');
          proc.kill();
          seen = DateTime.now();
        }
      }
      await _read();
      final state = '${status['state'] ?? ''}';
      if (state == 'done') {
        remote.finished('done', '${status['file'] ?? (status['result'] is Map ? (status['result'] as Map)['file'] : '')}', null);
        return true;
      }
      if (_cancel || state == 'cancelled') {
        remote.finished('setup', null, null, cancelledBy: 'the user');
        return true;
      }
      if (state == 'failed' && code != exportRestartCode) {
        remote.finished('failed', null, '${status['error'] ?? 'Export failed'}');
        return true;
      }
      if (!rendered && code != exportRestartCode) {
        AppLog.warning('export', 'The export process ended before its first picture (code $code)');
        return false;
      }
      if (restarts >= maxRestarts) {
        remote.finished('failed', null, 'The export stopped $restarts times at ${status['at_seconds'] ?? '?'} s (${status['on_screen'] ?? ''}). '
            'This scene is too heavy for the graphics memory.');
        return true;
      }
      restarts++;
      AppLog.warning('export', 'The export process ended (code $code): starting it again, try $restarts');
    }
  }

  Future<String?> _read() async {
    try {
      final text = await statusFile(dir).readAsString();
      status = Map<String, dynamic>.from(jsonDecode(text) as Map);
      return text;
    } catch (_) {
      return null; // not there yet, or being written
    }
  }

  /// In the export process: writes [json] so that the editor never reads half of it.
  static Future<void> report(Directory d, Map<String, dynamic> json) async {
    try {
      final tmp = File('${statusFile(d).path}.tmp');
      await tmp.writeAsString(jsonEncode({...json, 'n': _n++, 'time': DateTime.now().millisecondsSinceEpoch}), flush: true);
      await tmp.rename(statusFile(d).path);
    } catch (_) {}
  }

  static int _n = math.Random().nextInt(1000);
}
