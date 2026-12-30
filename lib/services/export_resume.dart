// win-56: an export that goes on after the app stopped or was started again.
import 'dart:convert';
import 'dart:io';

import '../platform/win_tools.dart';

/// The export running now, kept in a small file until it ends. If the app dies
/// (or its graphics driver does), the next start finds it and goes on: the
/// finished pieces are still there.
class ExportNote {
  final String project, name;
  final int shortSide;
  final bool high;
  final double? fps, from, to;
  final String encoder;
  final String? folder, fileName;

  /// How often the app has already been started again for this export.
  final int tries;

  /// Go on by itself at the next start (the app started itself again).
  final bool auto;
  final int percent;

  const ExportNote({
    required this.project,
    this.name = '',
    this.shortSide = 1080,
    this.high = true,
    this.fps,
    this.from,
    this.to,
    this.encoder = 'auto',
    this.folder,
    this.fileName,
    this.tries = 0,
    this.auto = false,
    this.percent = 0,
  });

  ExportNote copyWith({int? tries, bool? auto, int? percent}) => ExportNote(
        project: project,
        name: name,
        shortSide: shortSide,
        high: high,
        fps: fps,
        from: from,
        to: to,
        encoder: encoder,
        folder: folder,
        fileName: fileName,
        tries: tries ?? this.tries,
        auto: auto ?? this.auto,
        percent: percent ?? this.percent,
      );

  Map<String, dynamic> toJson() => {
        'project': project,
        'name': name,
        'shortSide': shortSide,
        'high': high,
        if (fps != null) 'fps': fps,
        if (from != null) 'from': from,
        if (to != null) 'to': to,
        'encoder': encoder,
        if (folder != null) 'folder': folder,
        if (fileName != null) 'fileName': fileName,
        'tries': tries,
        'auto': auto,
        'percent': percent,
        'pid': pid,
      };

  static ExportNote? parse(String text) {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      final id = j['project'];
      if (id is! String || id.isEmpty) return null;
      return ExportNote(
        project: id,
        name: j['name'] as String? ?? '',
        shortSide: (j['shortSide'] as num? ?? 1080).toInt(),
        high: j['high'] as bool? ?? true,
        fps: (j['fps'] as num?)?.toDouble(),
        from: (j['from'] as num?)?.toDouble(),
        to: (j['to'] as num?)?.toDouble(),
        encoder: j['encoder'] as String? ?? 'auto',
        folder: j['folder'] as String?,
        fileName: j['fileName'] as String?,
        tries: (j['tries'] as num? ?? 0).toInt(),
        auto: j['auto'] as bool? ?? false,
        percent: (j['percent'] as num? ?? 0).toInt(),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<File> _file() async =>
      File('${(await WinTools.dataDir('settings')).path}${Platform.pathSeparator}export_running.json');

  static Future<void> write(ExportNote n) async {
    try {
      await (await _file()).writeAsString(jsonEncode(n.toJson()), flush: true);
    } catch (_) {}
  }

  static Future<void> clear() async {
    try {
      final f = await _file();
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  static Future<bool> _runs(Object? id) async {
    if (id is! int || id == pid || !Platform.isWindows) return false;
    try {
      final r = await Process.run('tasklist', ['/FI', 'PID eq $id', '/NH', '/FO', 'CSV']);
      return '${r.stdout}'.toLowerCase().contains('motionai');
    } catch (_) {
      return false;
    }
  }

  /// The export that was running when the app stopped; asked once per start.
  static Future<ExportNote?> take() async {
    try {
      final f = await _file();
      if (!await f.exists()) return null;
      final age = DateTime.now().difference(await f.lastModified());
      final text = await f.readAsString();
      final n = parse(text);
      // Another MotionAI is still exporting: its note stays.
      if (n != null && !n.auto && await _runs((jsonDecode(text) as Map)['pid'])) return null;
      await f.delete();
      return age.inHours > 24 ? null : n;
    } catch (_) {
      return null;
    }
  }
}

/// The graphics driver dropped the app's drawing context: nothing can be drawn
/// any more until the app starts again.
bool isGraphicsLost(Object e) {
  final s = '$e'.toLowerCase();
  return s.contains('render context') || s.contains('context lost') || s.contains('device removed') || s.contains('device lost');
}
