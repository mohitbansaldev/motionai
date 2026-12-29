import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/ui/preview/preload.dart';

void main() {
  test('pictures of the next seconds are found, in nested comps too', () {
    final p = Project(id: 'p', name: 'T', main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 60));
    for (final id in ['a', 'b', 'c']) {
      p.media[id] = MediaAsset(id: id, type: MediaType.image, path: '/$id.png', name: id, width: 2048, height: 1152);
    }
    for (final c in <Map<String, dynamic>>[
      {'op': 'add_layer', 'type': 'image', 'id': 'la', 'media': 'a', 'start': 0, 'duration': 5},
      {'op': 'add_layer', 'type': 'image', 'id': 'lb', 'media': 'b', 'start': 12, 'duration': 5},
      {'op': 'add_layer', 'type': 'image', 'id': 'lc', 'media': 'c', 'start': 40, 'duration': 5},
      {'op': 'precompose', 'layers': ['lb'], 'id': 'N', 'layer_id': 'n'},
    ]) {
      EditCommands.runAtomic(p, c);
    }
    expect(picturesNear(p, p.main, 0, 5, maxWidth: 1280).keys, ['/a.png|1280']);
    expect(picturesNear(p, p.main, 8, 13, maxWidth: 1280).keys, ['/b.png|1280']);
    expect(picturesNear(p, p.main, 20, 30, maxWidth: 1280), isEmpty);
  });
}
