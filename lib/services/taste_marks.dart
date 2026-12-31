import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/model/layer.dart';
import '../core/model/project.dart';

/// win-60: a stretch of a video the user held 👍 or 👎 on.
class TasteMark {
  final String project, projectName, comp, scene;
  final double from, to;
  final bool good;
  final DateTime at;
  final List<String> shown; // names of what was on screen in it
  const TasteMark(
      {required this.project, required this.projectName, required this.comp, required this.scene, required this.from, required this.to, required this.good, required this.at, this.shown = const []});

  Map<String, dynamic> toJson() => {
        'project': project, 'project_name': projectName, 'comp': comp, 'scene': scene, 'from': double.parse(from.toStringAsFixed(2)),
        'to': double.parse(to.toStringAsFixed(2)), 'verdict': good ? 'liked' : 'disliked', 'at': at.toIso8601String(), 'on_screen': shown,
      };

  static TasteMark fromJson(Map<String, dynamic> j) => TasteMark(
        project: '${j['project']}', projectName: '${j['project_name'] ?? ''}', comp: '${j['comp'] ?? 'main'}', scene: '${j['scene'] ?? ''}',
        from: (j['from'] as num? ?? 0).toDouble(), to: (j['to'] as num? ?? 0).toDouble(), good: j['verdict'] == 'liked',
        at: DateTime.tryParse('${j['at'] ?? ''}') ?? DateTime.fromMillisecondsSinceEpoch(0), shown: [for (final s in j['on_screen'] as List? ?? const []) '$s'],
      );

  /// What the video shows between [from] and [to] of comp [c].
  static TasteMark of(Project p, Composition c, double from, double to, bool good) {
    final on = [
      for (final l in c.layers)
        if (l.visible && l.type != LayerType.audio && l.type != LayerType.nullObject && l.start < to && l.end > from) l,
    ];
    var marks = [for (final m in c.markers) if (m.layerId == null && m.time <= from + 0.05) m]..sort((a, b) => a.time.compareTo(b.time));
    // "T2 Round photos" names the scene; a note inside it ("money moves") does not.
    final numbered = [for (final m in marks) if (RegExp(r'^[A-Z]{1,2}\d+\s').hasMatch(m.label)) m];
    if (numbered.isNotEmpty) marks = numbered;
    return TasteMark(
        project: p.id, projectName: p.name, comp: c.id == p.main.id ? 'main' : c.id, scene: marks.isEmpty ? c.name : marks.last.label, from: from, to: to, good: good,
        at: DateTime.now(), shown: [for (final l in on.take(12)) l.name]);
  }
}

/// All marks of all projects in one place: Documents\MotionAI_Files\taste
/// (marks.json for programs, taste.md to read).
class TasteMarks extends ChangeNotifier {
  TasteMarks._();
  static final TasteMarks instance = TasteMarks._();

  /// Where they are kept (tests set it).
  static Future<Directory> Function() folder =
      () async => Directory([(await getApplicationDocumentsDirectory()).path, 'MotionAI_Files', 'taste'].join(Platform.pathSeparator));

  final List<TasteMark> all = [];
  Future<void>? _loading;

  Future<void> load() => _loading ??= () async {
        try {
          final j = jsonDecode(await File('${(await folder()).path}${Platform.pathSeparator}marks.json').readAsString());
          all.insertAll(0, [for (final m in (j as Map)['marks'] as List) TasteMark.fromJson(Map<String, dynamic>.from(m as Map))]);
        } catch (_) {} // none yet
        notifyListeners();
      }();

  @visibleForTesting
  void reset() {
    all.clear();
    _loading = null;
  }

  List<TasteMark> of(Project p, Composition c) {
    final id = c.id == p.main.id ? 'main' : c.id;
    return [for (final m in all) if (m.project == p.id && m.comp == id) m];
  }

  /// Keeps [m]. The other verdict on the same moments goes: the last word counts.
  Future<void> add(TasteMark m) async {
    await load();
    all.removeWhere((o) => o.project == m.project && o.comp == m.comp && math.min(o.to, m.to) - math.max(o.from, m.from) > 0.6 * (o.to - o.from));
    all.add(m);
    notifyListeners();
    await _save();
  }

  Future<void> remove(TasteMark m) async {
    all.remove(m);
    notifyListeners();
    await _save();
  }

  Future<void> _write = Future.value();
  Future<void> _save() => _write = _write.then((_) async {
        final d = await folder();
        await d.create(recursive: true);
        final s = Platform.pathSeparator;
        final tmp = File('${d.path}${s}marks.json.tmp');
        await tmp.writeAsString(jsonEncode({'marks': [for (final m in all) m.toJson()]}), flush: true);
        await tmp.rename('${d.path}${s}marks.json');
        await File('${d.path}${s}taste.md').writeAsString(text(all), flush: true);
      }).catchError((Object _) {});

  static String clock(double t) => '${t ~/ 60}:${(t % 60).toStringAsFixed(1).padLeft(4, '0')}';

  static String text(List<TasteMark> marks) {
    final b = StringBuffer('# What Mohit liked and did not like\n\nMade in MotionAI by holding thumbs up or thumbs down while the video plays. '
        'Read this before building a scene: do more of the first list, avoid the second.\n');
    for (final good in [true, false]) {
      b.write('\n## ${good ? 'Liked' : 'Not liked'}\n');
      final list = [for (final m in marks) if (m.good == good) m]..sort((a, b) => b.at.compareTo(a.at));
      if (list.isEmpty) b.write('(nothing yet)\n');
      for (final m in list) {
        b.write('- ${m.projectName}, ${m.scene}, ${clock(m.from)}–${clock(m.to)}'
            '${m.comp == 'main' ? '' : ' of comp ${m.comp}'}: ${m.shown.isEmpty ? '' : m.shown.join(', ')} (${m.at.toIso8601String().substring(0, 10)})\n');
      }
    }
    return b.toString();
  }
}
