import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/model/project.dart';

/// Saves projects as JSON files and keeps imported media in the app's
/// private documents folder (so files never disappear from a cache).
class ProjectStorage {
  Directory? _root;

  Future<Directory> _dir(String name) async {
    _root ??= await getApplicationDocumentsDirectory();
    final d = Directory('${_root!.path}/motionai/$name');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  Future<List<Project>> listProjects() async {
    final d = await _dir('projects');
    final out = <Project>[];
    await for (final f in d.list()) {
      if (f is File && f.path.endsWith('.json')) {
        try {
          out.add(Project.fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>));
        } catch (_) {
          // Skip unreadable files rather than crash the project list.
        }
      }
    }
    out.sort((a, b) => b.modified.compareTo(a.modified));
    return out;
  }

  Future<void> _saving = Future.value();

  /// One save at a time (win-51: two at once fought over the same file), and
  /// again when another program (antivirus, backup) holds the file a moment.
  Future<void> save(Project p) {
    final run = _saving.then((_) => _save(p));
    _saving = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> _save(Project p) async {
    final d = await _dir('projects');
    final last = File('${d.path}/${p.id}.json');
    if (await _wouldEmpty(p, last)) return; // win-60
    p.modified = DateTime.now();
    final tmp = File('${d.path}/${p.id}.json.tmp');
    await tmp.writeAsString(jsonEncode(p.toJson()), flush: true);
    for (int i = 0;; i++) {
      try {
        await tmp.rename('${d.path}/${p.id}.json');
        await _daily(p, last); // win-60
        return;
      } on FileSystemException {
        if (i >= 6) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 60 << i));
      }
    }
  }

  // win-60 >>> nothing is lost by a save
  /// Projects whose full file was kept because the open one had become empty.
  final ValueNotifier<Set<String>> keptFull = ValueNotifier(const {});
  final Set<String> _emptyOk = {};
  final Map<String, int> _content = {}; // what the file on disk holds, once known

  /// Layers and media of a project: 0 = nothing in it.
  static int contentOf(Map<String, dynamic> j) {
    int n(Object? c) => c is Map ? (c['layers'] as List? ?? const []).length : 0;
    return n(j['main']) + [for (final c in j['comps'] as List? ?? const []) n(c)].fold<int>(0, (a, b) => a + b);
  }

  static int contentIn(Project p) => p.main.layers.length + p.comps.values.fold<int>(0, (a, c) => a + c.layers.length);

  /// An empty project never goes over a full file: the file stays, and the user is asked.
  Future<bool> _wouldEmpty(Project p, File last) async {
    final now = contentIn(p);
    if (now > 0) {
      _content[p.id] = now;
      _emptyOk.remove(p.id);
      if (keptFull.value.contains(p.id)) keptFull.value = {...keptFull.value}..remove(p.id);
      return false;
    }
    if (_emptyOk.contains(p.id)) return false;
    if (_content[p.id] == null) {
      try {
        _content[p.id] = contentOf(jsonDecode(await last.readAsString()) as Map<String, dynamic>);
      } catch (_) {
        _content[p.id] = 0; // new project
      }
    }
    if (_content[p.id]! < 3) return false;
    if (!keptFull.value.contains(p.id)) keptFull.value = {...keptFull.value, p.id};
    return true;
  }

  /// The user really wants it empty: a copy of the full one is kept first.
  Future<void> allowEmpty(Project p) async {
    final last = File('${(await _dir('projects')).path}/${p.id}.json');
    if (await last.exists()) await last.copy('${(await _dir('versions/${p.id}')).path}/${DateTime.now().millisecondsSinceEpoch}_full before it was emptied.json');
    _emptyOk.add(p.id);
    keptFull.value = {...keptFull.value}..remove(p.id);
    await save(p);
  }

  /// The full project as it is on disk.
  Future<String> savedJson(String id) async => File('${(await _dir('projects')).path}/$id.json').readAsString();

  final Map<String, DateTime> _backed = {};
  static const _keepDays = 14;

  /// A copy a day outside the app's own folder: Documents/MotionAI_Backups/<project>.
  /// The day's copy is renewed at most every 10 minutes.
  Future<void> _daily(Project p, File saved) async {
    final now = DateTime.now(), at = _backed[p.id];
    if (at != null && now.difference(at).inMinutes < 10 || contentIn(p) == 0) return;
    _backed[p.id] = now;
    try {
      String two(int n) => n.toString().padLeft(2, '0');
      final name = p.name.replaceAll(RegExp(r'[^\w\- ]'), '').trim();
      final d = Directory('${_root!.path}/MotionAI_Backups/${name.isEmpty ? 'Project' : name}_${p.id}');
      await d.create(recursive: true);
      await saved.copy('${d.path}/${now.year}-${two(now.month)}-${two(now.day)}.json');
      final days = [await for (final f in d.list()) if (f is File && f.path.endsWith('.json')) f]..sort((a, b) => b.path.compareTo(a.path));
      for (final f in days.skip(_keepDays)) {
        await f.delete();
      }
    } catch (_) {} // a backup must never stop the save
  }
  // <<< win-60

  // win-51 >>> the project open now, to offer it again after a crash
  Future<void> setOpen(String? id) async {
    try {
      final f = File('${(await _dir('state')).path}/open.txt');
      if (id != null) {
        await f.writeAsString(id);
      } else if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  /// Id of the project that was open when the app stopped unexpectedly.
  Future<String?> lastOpen() async {
    try {
      final f = File('${(await _dir('state')).path}/open.txt');
      if (!await f.exists()) return null;
      final id = (await f.readAsString()).trim();
      await f.delete();
      return id.isEmpty ? null : id;
    } catch (_) {
      return null;
    }
  }
  // <<< win-51

  // win-51 >>> versions: copies of a project to go back to
  static const _keepVersions = 60; // win-60: more, as one is made by itself every few minutes

  /// Keeps the project as it is now; [label] says why ("before Claude", "my version").
  Future<void> saveVersion(Project p, String label) async {
    final json = jsonEncode(p.toJson()); // now, before any await: later edits must not get in
    final d = await _dir('versions/${p.id}');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final name = label.replaceAll(RegExp(r'[^\w\- ]'), '').trim();
    await File('${d.path}/${stamp}_$name.json').writeAsString(json, flush: true);
    final all = await versions(p);
    for (final v in all.skip(_keepVersions)) {
      File(v.path).delete().ignore();
    }
  }

  /// Newest first.
  Future<List<ProjectVersion>> versions(Project p) async {
    final d = await _dir('versions/${p.id}');
    final out = <ProjectVersion>[];
    await for (final f in d.list()) {
      final m = RegExp(r'(\d{10,})_([^/\\]*)\.json$').firstMatch(f.path);
      if (f is File && m != null) out.add(ProjectVersion(f.path, DateTime.fromMillisecondsSinceEpoch(int.parse(m.group(1)!)), m.group(2)!));
    }
    return out..sort((a, b) => b.at.compareTo(a.at));
  }
  // <<< win-51

  Future<void> delete(Project p) async {
    final d = await _dir('projects');
    final f = File('${d.path}/${p.id}.json');
    if (await f.exists()) await f.delete();
  }

  Future<String> mediaDir() async => (await _dir('media')).path;

  /// Copies a picked file into app storage and returns the new path.
  Future<String> importFile(String sourcePath, String assetId) async {
    final d = await _dir('media');
    final dot = sourcePath.lastIndexOf('.');
    final ext = dot >= 0 ? sourcePath.substring(dot) : '';
    final dest = '${d.path}/$assetId$ext';
    await File(sourcePath).copy(dest);
    return dest;
  }
}

/// win-51: one kept copy of a project.
class ProjectVersion {
  final String path;
  final DateTime at;
  final String label;
  const ProjectVersion(this.path, this.at, this.label);
}
