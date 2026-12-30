import '../state/editor_controller.dart';
import 'asset_library.dart';

/// win-56: pictures just pulled from Flow go into the open project too, so
/// "picture → keyed, cut to size, ready to place" is one step.
class FlowToProject {
  /// [result]: what LibraryOps.importFolder returned.
  static Future<List<Map<String, dynamic>>> add(EditorController c, Object? result, {AssetLibrary? library, String? mediaDir}) async {
    final list = result is Map ? result['assets'] : null;
    if (list is! List || list.isEmpty) return const [];
    final lib = library ?? await AssetLibrary.shared();
    final dir = mediaDir ?? await c.storage.mediaDir();
    final out = <Map<String, dynamic>>[];
    c.beginGesture(); // one undo step
    try {
      for (final a in list) {
        final id = a is Map ? '${a['id'] ?? ''}' : '';
        if (id.isEmpty) continue;
        final asset = lib.byId(id);
        if (asset == null) continue;
        final m = await lib.importInto(c.project, id, mediaDir: dir);
        out.add({'media': m.id, 'name': m.name, 'width': m.width.round(), 'height': m.height.round(), 'transparent': asset.transparent});
      }
    } finally {
      c.endGesture();
    }
    return out;
  }
}
