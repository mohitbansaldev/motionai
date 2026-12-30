// win-59: footage from public libraries.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:motionai/core/model/project.dart';
import 'package:motionai/remote/fetch_media.dart';
import 'package:motionai/remote/mcp_protocol.dart';
import 'package:motionai/remote/remote_export.dart';
import 'package:motionai/remote/remote_tools.dart';
import 'package:motionai/services/project_storage.dart';
import 'package:motionai/state/editor_controller.dart';

class _Mem extends ProjectStorage {
  @override
  Future<void> save(Project p) async {}
  @override
  Future<void> saveVersion(Project p, String why) async {}
}

class _Host implements RemoteHost {
  _Host(this.open);
  EditorController? open;
  final List<String> imported = [];
  @override
  EditorController? get editor => open;
  @override
  ProjectStorage get storage => _Mem();
  @override
  String get screen => 'editor';
  @override
  Future<EditorController> showProject(Project p) async => open!;
  @override
  Future<void> closeProject() async {}
  @override
  Future<Uint8List> renderPng(EditorController c, double time, int width) async => Uint8List(0);
  @override
  Future<void> showExport(EditorController c, RemoteExport r) async {}
  @override
  Future<List<MediaAsset>> importPaths(EditorController c, List<String> paths, List<String> errors) async {
    imported.addAll(paths);
    return [MediaAsset(id: 'vid1', type: MediaType.video, path: 'x.mp4', name: 'x', width: 640, height: 480, duration: 6)];
  }
  @override
  Future<Map<String, dynamic>> resolveLibrary(EditorController c, Map<String, dynamic> values) async => values;
  @override
  void projectsChanged() {}
}

const _film = 'https://archive.org/download/1961-04-19_Cuba_Invaded/1961-04-19_Cuba_Invaded.mp4';

void main() {
  test('only public libraries over https', () {
    expect(FetchMedia.check(_film).host, 'archive.org');
    expect(FetchMedia.check('https://upload.wikimedia.org/a/b.jpg').host, 'upload.wikimedia.org');
    for (final bad in ['http://archive.org/a.mp4', 'https://evilarchive.org/a.mp4', 'https://archive.org.evil.com/a', 'file:///c:/secret.txt', 'C:\\secret.txt', 'https://127.0.0.1/a', '']) {
      expect(() => FetchMedia.check(bad), throwsArgumentError, reason: bad);
    }
    expect(FetchMedia.isPicture(Uri.parse('https://a/b.JPG')), isTrue);
    expect(FetchMedia.isPicture(Uri.parse(_film)), isFalse);
    expect(FetchMedia.fileName('..\\..\\Bay of Pigs: 1961', 'mp4'), isNot(contains('.\\')));
  });

  test('clip, sheet and info', () async {
    final c = EditorController(Project(id: 'p59', name: 'P', main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 20)), _Mem());
    final host = _Host(c);
    final calls = <List<String>>[];
    final png = img.encodePng(img.Image(width: 32, height: 24));
    final t = RemoteTools(host)
      ..fetcher = FetchMedia(run: (exe, args) async {
        calls.add(args);
        if (args.contains('-show_entries')) return ProcessResult(1, 0, 'width=640\nheight=480\navg_frame_rate=30000/1001\nduration=95.5\n', '');
        if (args.last == '-') return ProcessResult(1, 0, Uint8List.fromList([...png, ...List.filled(100, 0)]), '');
        File(args.last).writeAsBytesSync(List.filled(5000, 1));
        return ProcessResult(1, 0, <int>[], '');
      });
    expect(kMcpToolNames, contains('fetch_media'));
    final info = await t.callTool('fetch_media', {'url': _film, 'mode': 'info'});
    expect(info.structured!['duration'], 95.5);
    final sheet = await t.callTool('fetch_media', {'url': _film, 'mode': 'sheet', 'count': 5});
    expect(sheet.isError, isFalse, reason: '${sheet.content.last}');
    expect(sheet.content.first['type'], 'image');
    calls.clear();
    final clip = await t.callTool('fetch_media', {'url': _film, 'start': 12.5, 'duration': 6, 'name': 'Cuba invaded', 'source': 'Universal Newsreel, public domain'});
    expect(clip.isError, isFalse, reason: '${clip.content.last}');
    final a = calls.single;
    expect(a[a.indexOf('-ss') + 1], '12.500');
    expect(a.indexOf('-ss'), lessThan(a.indexOf('-i')), reason: 'seeks before it reads');
    expect(a, contains('-an'));
    expect(c.project.media['vid1']!.name, 'Cuba invaded');
    expect(c.project.media['vid1']!.description, contains('public domain'));
    expect(File(host.imported.single).existsSync(), isFalse, reason: 'the temporary file is gone');
    expect((await t.callTool('fetch_media', {'url': _film, 'duration': 900})).isError, isTrue);
    expect((await t.callTool('fetch_media', {'url': 'https://example.com/a.mp4'})).isError, isTrue);
    c.dispose();
  });
}
