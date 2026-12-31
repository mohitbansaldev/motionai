import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/model/project.dart';
import '../core/presets/scene_pack.dart';
import '../core/presets/templates.dart';
import '../services/app_log.dart';
import '../services/project_storage.dart';
import 'asset_library.dart';

/// win-60: scene templates in the library: storing them with their pictures
/// and sounds, and taking in packs from Documents\MotionAI_Files\templates.
class TemplatePacks {
  /// Keeps [t] (made from [p]) for every project: its media is copied into the library.
  static Future<SceneTemplate> store(AssetLibrary lib, Project p, SceneTemplate t, {int order = 0}) async {
    final asset = <String, String>{};
    final media = <Map<String, dynamic>>[];
    for (final m in t.media) {
      final id = '${m['id']}', a = p.media[id];
      if (a == null) continue;
      if (!await File(a.path).exists()) throw FileSystemException('A file of "${t.name}" is missing', a.path);
      final kept = await lib.addMedia(a, origin: p.name);
      asset[id] = 'lib:${kept.id}';
      media.add({...m, 'asset': asset[id]}..remove('path'));
    }
    final out = t.withMedia(media, [for (final s in t.slots) s.isMedia && asset[s.initial] != null ? s.withInitial(asset[s.initial]) : s]);
    await lib.saveTemplate({...out.toJson(), 'order': order.toString().padLeft(3, '0')});
    return out;
  }

  /// Every marked part of [p] as a template. Returns the names kept and what went wrong.
  static Future<(List<String>, List<String>)> storeProject(AssetLibrary lib, Project p, {String category = SceneTemplates.pack}) async {
    final ok = <String>[], failed = <String>[];
    for (final (i, t) in ScenePack.fromMarkers(p, category: category).indexed) {
      try {
        ok.add((await store(lib, p, t, order: i)).name);
      } catch (e) {
        failed.add('${t.name}: $e');
      }
    }
    return (ok, failed);
  }

  /// [t] with its library pictures and sounds brought into [p].
  static Future<SceneTemplate> resolve(Project p, ProjectStorage storage, SceneTemplate t) async {
    if (!t.media.any((m) => '${m['asset'] ?? ''}'.startsWith('lib:'))) return t;
    final lib = await AssetLibrary.shared();
    final dir = await storage.mediaDir();
    final id = <String, String>{};
    final media = <Map<String, dynamic>>[];
    for (final m in t.media) {
      final a = '${m['asset'] ?? ''}';
      if (a.startsWith('lib:')) id[a] = (await lib.importInto(p, a, mediaDir: dir)).id;
      media.add({...m, if (id[a] != null) 'asset': id[a]});
    }
    return t.withMedia(media, [for (final s in t.slots) id[s.initial] != null ? s.withInitial(id[s.initial]) : s]);
  }

  static Future<Directory> folder() async =>
      Directory([(await getApplicationDocumentsDirectory()).path, 'MotionAI_Files', 'templates'].join(Platform.pathSeparator));

  /// Takes in new or changed pack files ({project: <project json or project id>, category?}). Each one once.
  static Future<List<String>> installNew({AssetLibrary? library, Directory? from}) async {
    final dir = from ?? await folder();
    if (!await dir.exists()) return const [];
    final lib = library ?? await AssetLibrary.shared();
    final note = File('${lib.root.path}${Platform.pathSeparator}packs.json');
    var seen = <String, dynamic>{};
    try {
      seen = Map<String, dynamic>.from(jsonDecode(await note.readAsString()) as Map);
    } catch (_) {}
    final out = <String>[];
    await for (final f in dir.list()) {
      if (f is! File || !f.path.toLowerCase().endsWith('.json')) continue;
      final name = f.uri.pathSegments.last;
      try {
        final st = await f.stat();
        var mark = '${st.size}-${st.modified.millisecondsSinceEpoch}';
        final j = Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map);
        var body = j['project'] ?? j;
        if (body is String) {
          // The id of a project on this computer: taken in again when that project was changed.
          final own = File([(await getApplicationDocumentsDirectory()).path, 'motionai', 'projects', '${body.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '')}.json'].join(Platform.pathSeparator));
          final os = await own.stat();
          mark = '$mark-${os.size}-${os.modified.millisecondsSinceEpoch}';
          if (seen[name] == mark) continue;
          body = jsonDecode(await own.readAsString());
        }
        if (seen[name] == mark) continue;
        final p = Project.fromJson(Map<String, dynamic>.from(body as Map));
        final (ok, failed) = await storeProject(lib, p, category: '${j['category'] ?? SceneTemplates.pack}');
        out.addAll(ok);
        for (final x in failed) {
          AppLog.warning('templates', '$name: $x');
        }
        if (failed.isEmpty) {
          seen[name] = mark;
          await note.writeAsString(jsonEncode(seen), flush: true);
        }
      } catch (e) {
        AppLog.warning('templates', '$name could not be read: $e');
      }
    }
    if (out.isNotEmpty) AppLog.add('info', 'templates', '${out.length} templates ready');
    return out;
  }
}
